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
    /// The Stop note typed since the running Work session started; the next one shows it.
    internal var pendingStopNote: String?
    /// The Stop note the running Work session shows; its end clears it.
    internal var stopNote: String?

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
    mutate { state, moment in
      if state.configLost { tamper(.configLost, at: moment, in: &state) }
      guard let earlierBoot = state.earlierBoot else {
        return
      }
      state.journal.forgetOpenSection()
      if case .onBreak = earlierBoot.state { tamper(.restartDuringBreak, at: moment, in: &state) }
    }
    // A save of its own, so a crash before trigger 5 is in the Journal queue still reports it on the next start.
    mutate { state, _ in state.earlierBoot = nil }
  }

  /// Called every second: passes deadlines with no client connected, auto-starts, and watches for tampering.
  public func tick() {
    mutate { state, moment in
      catchUp(&state, at: moment)
      autoStart(&state, at: moment)
      for found in state.watch.check(host, at: moment) { tamper(found, at: moment, in: &state) }
      state.alerts.queuePings(at: moment.now, appAttached: !state.apps.isEmpty)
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
    mutate { state, moment in
      if case .attachApp(let activity) = request {
        state.apps.insert(connection)
        state.lastActivity.take(activity, at: moment.now)
      }
      catchUp(&state, at: moment)
      return answer(request, at: moment, in: &state)
    }
  }

  /// The connection closed.
  ///
  /// If it was the app and a break is on, the lock is gone: trigger 1.
  public func disconnected(_ connection: ConnectionID) {
    mutate { state, moment in
      catchUp(&state, at: moment)
      guard state.apps.remove(connection) != nil, case .onBreak = state.timeline.state else {
        return
      }
      tamper(.appGoneDuringBreak, at: moment, in: &state)
    }
  }

  private func answer(_ request: DaemonRequest, at moment: Moment, in state: inout State) -> DaemonResponse {
    switch request {
    case .status, .attachApp:
      return .status(status(state, at: moment))

    case .start(let minutes, let label):
      let plan = Plan.single(label: label, minutes: minutes)
      return refusalOrStatus(begin(plan, autoStarted: false, at: moment, in: &state), state, at: moment)

    case .plan(let plan):
      return refusalOrStatus(begin(plan, autoStarted: false, at: moment, in: &state), state, at: moment)

    case .done:
      return answerChange(at: moment, in: &state) { timeline throws(TimelineError) in
        try timeline.finishSection(at: moment.now)
      }

    case .extend:
      return refusalOrStatus(extend(at: moment, in: &state), state, at: moment)

    case .report(let report):
      tamper(Self.tamper(for: report), at: moment, in: &state)
      return .ok

    case .checkIn, .skipCheckIn, .setIntention, .setStopNote, .review, .extendBreak, .today, .standupNote,
      .saveSection, .deleteSection:
      return answerLock(request, at: moment, in: &state)

    case .context:
      return .context(context(state, at: moment))

    case .settings, .changeSetting, .setPassword, .setAlerts, .authorizeUninstall, .setJournal, .setMeetingPatterns:
      return answerSettings(request, at: moment, in: &state)
    }
  }

  private func catchUp(_ state: inout State, at moment: Moment) {
    let totalSleep = clock.totalSleep
    let reading = state.lastActivity.reading(
      at: moment,
      slept: totalSleep - state.totalSleep,
      meetingPatterns: state.config.meetingPatterns
    )
    state.totalSleep = totalSleep
    // A Break that came due in a sleep past midnight belongs to the Day the sleep began.
    state.timeline.checkInZone = state.journal.zone(on: JournalDay.of(moment.wall(at: moment.now - reading.slept)))
    let events = state.timeline.catchUp(reading)
    state.timeline.checkInZone = zone(state, at: moment)
    if reading.didSleep { state.alerts.wokeUp() }
    record(events, at: moment, in: &state)
  }

  /// Starts the waiting intention as a section; with none, `status` asks for one on the lock.
  private func autoStart(_ state: inout State, at moment: Moment) {
    guard let minutes = autoStartMinutes(state, at: moment), let intention = state.timeline.pendingIntention else {
      return
    }
    begin(.single(label: intention, minutes: minutes), autoStarted: true, at: moment, in: &state)
  }

  /// The minutes a Work session may auto-start for now; nil unless idle.
  internal func autoStartMinutes(_ state: State, at moment: Moment) -> Int? {
    guard state.timeline.state == .idle else {
      return nil
    }
    return state.lastActivity.autoStartMinutes(
      at: moment, rules: state.config.rules, zone: zone(state, at: moment)
    )
  }

  internal func zone(_ state: State, at moment: Moment) -> CheckInZone? {
    state.journal.zone(on: moment.day)
  }

  /// Runs `body` under the lock; what it changed in the saved state is on disk before the lock opens.
  ///
  /// This is the only place the daemon reads `now` and the wall clock: everything in `body` runs at the one `Moment`.
  internal func mutate<Result>(_ body: (inout State, Moment) -> Result) -> Result {
    state.withLock { state in
      let before = state.saved
      let result = body(&state, Moment(now: clock.now, wall: host.wallClock))
      store.save(from: before, to: state.saved)
      return result
    }
  }

  deinit {
    // Every resource is a stored value that releases itself.
  }
}
