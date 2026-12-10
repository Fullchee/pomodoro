import Foundation
import Synchronization

/// The logic of `pomodorod`, free of XPC so contract tests drive it with a fake clock, host and HTTP client.
///
/// It is the only writer of the timeline.
public final class DaemonService: Sendable {
  /// Identifies one XPC connection.
  public typealias ConnectionID = Int

  internal struct State {
    internal var timeline: Timeline
    internal var config: DaemonConfig
    internal var lastTotalSleep: Duration
    internal var apps: Set<ConnectionID> = []
    internal var wrongPasswords = 0
    internal var activity: (report: Activity, at: MonotonicInstant)?
    internal var watch = HostWatch()
    internal var pings = PingSchedule()
    internal var lastCounted: [Int: MonotonicInstant] = [:]
    internal var outbox: [Delivery] = []
    internal var journal = JournalSync()
    internal var busy = BusyTimes.unread
    internal var busyCheckedAt: MonotonicInstant?
    /// The Journal's last sections for the Day timeline, and when they were last asked for.
    internal var journalToday: (sections: [DaySection], askedAt: MonotonicInstant)?
    internal var journalRetryAt: MonotonicInstant?
    /// The password hash can't be trusted, so every password-guarded request is refused.
    internal var configLost = false
  }

  /// Sleep shorter than this is read noise between the two mach clocks.
  internal static let minimumSleep = Duration.seconds(1)
  /// The app polls 4 times a second, so an older report means the app is gone.
  internal static let activityLifetime = Duration.seconds(activityLifetimeSeconds)
  /// The front check can fire many times a second; repeats of one trigger this close count once.
  internal static let tamperBurst = Duration.minutes(1)
  /// Pushes that keep failing are dropped past this, oldest first.
  internal static let outboxLimit = 100
  /// How often the Journal's and the Mac's busy times are re-read.
  public static let busyRefresh = Duration.minutes(busyRefreshMinutes)
  /// After a Journal call fails, the next pass waits this long.
  internal static let journalRetry = Duration.minutes(1)

  private static let activityLifetimeSeconds = 5
  private static let busyRefreshMinutes = 5

  internal let clock: any MonotonicClock
  internal let host: any HostState
  internal let http: any HTTPClient
  internal let store: FileDaemonStore
  internal let tamperLog: TamperLog?
  private let bootSession: String
  internal let passwordIterations: Int
  internal let log: @Sendable (DaemonLogEntry) -> Void
  internal let state: Mutex<State>

  /// Creates the service and restores its saved state.
  @preconcurrency
  public init(
    clock: any MonotonicClock,
    host: any HostState,
    http: any HTTPClient,
    store: FileDaemonStore,
    bootSession: String,
    passwordIterations: Int = PasswordHash.defaultIterations,
    log: @escaping @Sendable (DaemonLogEntry) -> Void
  ) {
    self.clock = clock
    self.host = host
    self.http = http
    self.store = store
    self.bootSession = bootSession
    self.passwordIterations = passwordIterations
    self.log = log

    tamperLog = Self.openTamperLog(store: store, log: log)
    let (config, configReadable) = Self.loadConfig(store: store, log: log)
    var initial = State(timeline: Timeline(rules: config.rules), config: config, lastTotalSleep: clock.totalSleep)
    initial.configLost = !configReadable || (store.passwordWasSet && config.password == nil)
    do {
      initial.journal = try store.loadJournal() ?? initial.journal
    } catch {
      log(.storeFailed("journal queue unreadable, starting empty: \(error)"))
    }
    let earlierBoot = Self.restoreTimeline(into: &initial, store: store, bootSession: bootSession, log: log)
    state = Mutex(initial)
    // Installs from before the marker existed, or whose marker write failed, get it now.
    if config.password != nil, !store.passwordWasSet {
      markPasswordSet()
    }
    state.withLock { state in
      if state.configLost {
        tamper(.configLost, in: &state)
      }
    }
    guard let earlierBoot else {
      return
    }
    state.withLock { state in
      state.journal.forgetOpenSection()
      if case .onBreak = earlierBoot.timeline.state { tamper(.restartDuringBreak, in: &state) }
      // Replaces the earlier boot's file, so another restart in this boot doesn't report trigger 5 again.
      saveTimeline(state)
      saveJournal(state)
    }
  }

  /// Called every second: passes deadlines with no client connected, auto-starts, and watches for tampering.
  public func tick() {
    state.withLock { state in
      catchUp(&state)
      autoStart(&state)
      let now = clock.now
      for found in state.watch.check(host, at: now) { tamper(found, in: &state) }
      state.outbox += state.pings.due(at: now, appAttached: !state.apps.isEmpty)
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
    state.withLock { state in
      if case .attachApp(let activity) = request {
        state.apps.insert(connection)
        state.activity = (activity, clock.now)
      }
      catchUp(&state)
      if state.configLost, request.changesSettings {
        return .failure(.configLost)
      }
      return answer(request, in: &state)
    }
  }

  /// The connection closed.
  ///
  /// If it was the app and a break is on, the lock is gone: trigger 1.
  public func disconnected(_ connection: ConnectionID) {
    state.withLock { state in
      catchUp(&state)
      guard state.apps.remove(connection) != nil, case .onBreak = state.timeline.state else {
        return
      }
      tamper(.appGoneDuringBreak, in: &state)
    }
  }

  /// The app's last report, or nil once it's too old to trust.
  internal func freshActivity(_ state: State) -> (report: Activity, at: MonotonicInstant)? {
    guard let activity = state.activity, clock.now - activity.at <= Self.activityLifetime else {
      return nil
    }
    return activity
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

    case .report(let report):
      tamper(Self.tamper(for: report), in: &state)
      return .ok

    case .checkIn, .skipCheckIn, .setIntention, .review, .extendBreak, .today, .standupNote:
      return answerLock(request, in: &state)

    case .context:
      return .context(context(state))

    case .settings, .changeSetting, .setPassword, .setAlerts, .authorizeUninstall, .setJournal, .setMeetingPatterns:
      return answerSettings(request, in: &state)
    }
  }

  private func answerSettings(_ request: DaemonRequest, in state: inout State) -> DaemonResponse {
    switch request {
    case .settings:
      return .settings(state.config.rules, meetingPatterns: state.config.meetingPatterns)

    case .changeSetting(let name, let value, let password):
      return changeSetting(name, to: value, password: password, in: &state)

    case .setPassword(let current, let new):
      return setPassword(current: current, new: new, in: &state)

    case .setAlerts(let alerts, let password):
      return setAlerts(alerts, password: password, in: &state)

    case .authorizeUninstall(let password):
      return authorizeUninstall(password: password, in: &state)

    case .setJournal(let journal, let password):
      return setJournal(journal, password: password, in: &state)

    case .setMeetingPatterns(let patterns, let password):
      return setMeetingPatterns(patterns, password: password, in: &state)

    case .status, .attachApp, .start, .plan, .done, .report, .checkIn, .skipCheckIn, .context, .setIntention, .review,
      .extendBreak, .today, .standupNote:
      preconditionFailure("answer(_:in:) handles every request that isn't about settings")
    }
  }

  private func catchUp(_ state: inout State) {
    let now = clock.now
    let totalSleep = clock.totalSleep
    let slept = totalSleep - state.lastTotalSleep
    state.lastTotalSleep = totalSleep
    let activity = freshActivity(state)
    let inCall = activity?.report.call.isCall ?? false
    let before = state.timeline
    var events: [TimelineEvent]
    let didSleep = slept >= Self.minimumSleep
    if didSleep {
      events = state.timeline.systemSlept(from: now - slept, to: now)
      state.pings.wokeUp()
    } else {
      events = state.timeline.advance(to: now, inCall: inCall, heldMeetingDay: heldMeetingDay(activity, in: state))
    }
    if let event = busy(state).nextStart(after: host.wallClock) {
      let untilEvent = Duration.seconds(event.timeIntervalSince(host.wallClock))
      state.timeline.endSection(by: now + untilEvent - .minutes(state.timeline.rules.minutesBeforeEvent), at: now)
    }
    // Calls look idle, so idle only counts with no call.
    if let activity, !inCall {
      events += state.timeline.idle(since: activity.at - .seconds(activity.report.idleSeconds), at: now)
    }
    // A call inside a Held meeting makes a Meeting hold, and its mic apps still go in the log.
    if let activity, inCall, events.contains(where: { if case .callHoldStarted = $0 { true } else { false } }) {
      log(.callHeld(activity.report.call))
    }
    record(events, autoStarted: false, in: &state)
    // A restart replays sleep since the saved total, so an unsaved short sleep would join the next one.
    // A meeting outlasting a call uses today's Meeting hold with no event, and a restart must not give it back.
    if events.isEmpty, didSleep || state.timeline != before {
      saveTimeline(state)
    }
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
  private func autoStartMinutes(_ state: State) -> Int? {
    guard state.timeline.state == .idle, let activity = freshActivity(state), activity.report.isActive else {
      return nil
    }
    let base = min(Rules.defaultSectionMinutes, state.config.rules.maxSectionMinutes(zone: zone(state)))
    let gap = state.config.rules.minutesBeforeEvent
    return busy(state).autoStartMinutes(at: host.wallClock, base: base, gapMinutes: gap)
  }

  /// Today's busy times from the Journal and the Mac's own Calendar together.
  ///
  /// The app's last read stays after it quits, as the Journal's does after a failed refresh. The Mac's reason comes
  /// first: only the user can turn Calendar access back on, while a Journal outage passes.
  internal func busy(_ state: State) -> BusyTimes {
    let today = JournalDay.of(host.wallClock)
    let local = state.activity?.report.busy ?? .unread
    let journal = state.config.journal == nil ? BusyTimes(day: today, source: .notSetUp) : state.busy
    return local.merged(with: journal, on: today)
  }

  internal func zone(_ state: State) -> CheckInZone? {
    state.journal.zone(on: JournalDay.of(host.wallClock))
  }

  internal func saveTimeline(_ state: State) {
    let saved = SavedTimeline(
      bootSession: bootSession,
      totalSleepNanoseconds: state.lastTotalSleep.nanoseconds,
      timeline: state.timeline
    )
    do {
      try store.save(saved)
    } catch {
      log(.storeFailed("timeline not saved: \(error)"))
    }
  }

  internal func saveJournal(_ state: State) {
    do {
      try store.save(state.journal)
    } catch {
      log(.storeFailed("journal queue not saved: \(error)"))
    }
  }

  internal func status(_ state: State) -> Status {
    var status = Status(state.timeline, at: clock.now)
    status.checkInDue = checkInDue(state)
    if state.timeline.state == .idle {
      status.intentionDue = autoStartMinutes(state) != nil && state.timeline.pendingIntention == nil
    }
    status.calendar = busy(state).source
    status.meetingHoldToday = meetingHoldToday(state)
    return status
  }

  deinit {
    // Every resource is a stored value that releases itself.
  }
}
