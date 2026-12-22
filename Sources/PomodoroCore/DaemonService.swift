public import Foundation
import Synchronization

/// The logic of `pomodorod`, free of XPC so contract tests drive it with a fake clock, host and HTTP client.
///
/// It is the only writer of the timeline.
public final class DaemonService: Sendable {
  /// Identifies one XPC connection.
  public typealias ConnectionID = Int

  /// The saved state's parts read as its own, so `state.timeline` is `state.saved.timeline`.
  @dynamicMemberLookup
  internal struct State {
    internal var saved: SavedState
    internal var apps: Set<ConnectionID> = []
    internal var wrongPasswords = 0
    internal var lastActivity = LastActivity()
    internal var watch = HostWatch()
    internal var alerts = AlertQueue()
    internal var journalPass = JournalPass()

    internal subscript<Value>(dynamicMember part: WritableKeyPath<SavedState, Value>) -> Value {
      get { saved[keyPath: part] }
      set { saved[keyPath: part] = newValue }
    }
  }

  internal let clock: any MonotonicClock
  internal let host: any HostState
  internal let http: any HTTPClient
  private let store: FileDaemonStore
  internal let tamperLog: TamperLog?
  internal let passwordIterations: Int
  internal let log: @Sendable (DaemonLogEntry) -> Void
  internal let state: Mutex<State>

  /// Creates the service and restores the state saved in `directory`.
  @preconcurrency
  public init(
    clock: any MonotonicClock,
    host: any HostState,
    http: any HTTPClient,
    directory: URL,
    bootSession: String,
    passwordIterations: Int = PasswordHash.defaultIterations,
    log: @escaping @Sendable (DaemonLogEntry) -> Void
  ) {
    self.clock = clock
    self.host = host
    self.http = http
    self.passwordIterations = passwordIterations
    self.log = log
    tamperLog = Self.openTamperLog(in: directory, log: log)
    store = FileDaemonStore(directory: directory, bootSession: bootSession, log: log)
    state = Mutex(State(saved: store.restore(clockSleep: clock.totalSleep)))
    mutate { state in
      if state.configLost { tamper(.configLost, in: &state) }
      guard let earlierBoot = state.earlierBoot else {
        return
      }
      state.journal.forgetOpenSection()
      if case .onBreak = earlierBoot.state { tamper(.restartDuringBreak, in: &state) }
    }
    // A save of its own, so a crash before trigger 5 is in the Journal queue still reports it on the next start.
    mutate { $0.earlierBoot = nil }
  }

  /// Called every second: passes deadlines with no client connected, auto-starts, and watches for tampering.
  public func tick() {
    mutate { state in
      catchUp(&state)
      autoStart(&state)
      let now = clock.now
      for found in state.watch.check(host, at: now) { tamper(found, in: &state) }
      state.alerts.queuePings(at: now, appAttached: !state.apps.isEmpty)
    }
  }

  /// Sends what the daemon owes: pushes, pings and the Journal's calls.
  ///
  /// Failed ones wait for a later call.
  public func deliver() async {
    await deliverAlerts()
    await syncJournal()
  }

  /// Answers one request from the given connection.
  public func handle(_ request: DaemonRequest, from connection: ConnectionID) -> DaemonResponse {
    mutate { state in
      if case .attachApp(let activity) = request {
        state.apps.insert(connection)
        state.lastActivity.take(activity, at: clock.now)
      }
      catchUp(&state)
      return answer(request, in: &state)
    }
  }

  /// The connection closed.
  ///
  /// If it was the app and a break is on, the lock is gone: trigger 1.
  public func disconnected(_ connection: ConnectionID) {
    mutate { state in
      catchUp(&state)
      guard state.apps.remove(connection) != nil, case .onBreak = state.timeline.state else {
        return
      }
      tamper(.appGoneDuringBreak, in: &state)
    }
  }

  private func answer(_ request: DaemonRequest, in state: inout State) -> DaemonResponse {
    switch request {
    case .status, .attachApp:
      return .status(status(state))

    case .start(let minutes, let label):
      return start(.single(label: label, minutes: minutes), in: &state)

    case .plan(let plan):
      return start(plan, in: &state)

    case .done:
      return finish(in: &state)

    case .extend:
      return extend(in: &state)

    case .report(let report):
      tamper(Self.tamper(for: report), in: &state)
      return .ok

    case .checkIn, .skipCheckIn, .setIntention, .review, .extendBreak, .today, .standupNote, .saveSection,
      .deleteSection:
      return answerLock(request, in: &state)

    case .context:
      return .context(context(state))

    case .settings, .changeSetting, .setPassword, .setAlerts, .authorizeUninstall, .setJournal, .setMeetingPatterns:
      return answerSettings(request, in: &state)
    }
  }

  private func catchUp(_ state: inout State) {
    let totalSleep = clock.totalSleep
    let reading = state.lastActivity.reading(
      at: clock.now,
      wall: host.wallClock,
      slept: totalSleep - state.totalSleep,
      meetingPatterns: state.config.meetingPatterns
    )
    state.totalSleep = totalSleep
    let events = state.timeline.catchUp(reading)
    if reading.didSleep { state.alerts.wokeUp() }
    // A call inside a Held meeting makes a Meeting hold, and its mic apps still go in the log.
    let holdStarted = events.contains { if case .callHoldStarted = $0 { true } else { false } }
    if holdStarted, reading.inCall, let call = state.lastActivity.call(at: reading.now) {
      log(.callHeld(call))
    }
    record(events, in: &state)
  }

  /// Starts the waiting intention as a section; with none, `status` asks for one on the lock.
  private func autoStart(_ state: inout State) {
    guard let minutes = autoStartMinutes(state), let intention = state.timeline.pendingIntention else {
      return
    }
    begin(.single(label: intention, minutes: minutes), autoStarted: true, in: &state)
  }

  /// Idle and active with no event now: the default length, capped on a Storm or Rain Day.
  ///
  /// It ends before the next event. Unknown busy times mean no event.
  internal func autoStartMinutes(_ state: State) -> Int? {
    guard state.timeline.state == .idle else {
      return nil
    }
    let base = min(Rules.defaultSectionMinutes, state.config.rules.maxSectionMinutes(zone: zone(state)))
    let gap = state.config.rules.minutesBeforeEvent
    return state.lastActivity.autoStartMinutes(at: clock.now, wall: host.wallClock, base: base, gapMinutes: gap)
  }

  internal func zone(_ state: State) -> CheckInZone? {
    state.journal.zone(on: JournalDay.of(host.wallClock))
  }

  /// Runs `body` under the lock; what it changed in the saved state is on disk before the lock opens.
  internal func mutate<Result>(_ body: (inout State) -> Result) -> Result {
    state.withLock { state in
      let before = state.saved
      let result = body(&state)
      store.save(from: before, to: state.saved)
      return result
    }
  }

  deinit {
    // Every resource is a stored value that releases itself.
  }
}
