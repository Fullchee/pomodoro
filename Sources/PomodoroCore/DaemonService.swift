import Foundation
import Synchronization

/// `pomodorod`'s logic, free of XPC so contract tests drive it with a fake clock, host and HTTP client.
/// It is the only writer of the timeline.
public final class DaemonService: Sendable {
  public typealias ConnectionID = Int

  /// Sleep shorter than this is read noise between the two mach clocks.
  static let minimumSleep = Duration.seconds(1)
  /// The app polls 4 times a second, so an older report means the app is gone.
  static let activityLifetime = Duration.seconds(5)
  /// The front check can fire many times a second; repeats of one trigger this close count once.
  static let tamperBurst = Duration.seconds(60)
  /// Pushes that keep failing are dropped past this, oldest first.
  static let outboxLimit = 100

  private struct State {
    var timeline: Timeline
    var config: DaemonConfig
    var lastTotalSleep: Duration
    var apps: Set<ConnectionID> = []
    var wrongPasswords = 0
    var activity: (report: Activity, at: MonotonicInstant)?
    var watch = HostWatch()
    var pings = PingSchedule()
    var lastCounted: [Int: MonotonicInstant] = [:]
    var outbox: [Delivery] = []
  }

  private let clock: any MonotonicClock
  private let host: any HostState
  private let http: any HTTPClient
  private let store: FileDaemonStore
  private let tamperLog: TamperLog?
  private let bootSession: String
  private let passwordIterations: Int
  private let log: @Sendable (DaemonLogEntry) -> Void
  private let state: Mutex<State>

  public init(
    clock: any MonotonicClock, host: any HostState, http: any HTTPClient, store: FileDaemonStore,
    bootSession: String, passwordIterations: Int = PasswordHash.defaultIterations,
    log: @escaping @Sendable (DaemonLogEntry) -> Void
  ) {
    self.clock = clock
    self.host = host
    self.http = http
    self.store = store
    self.bootSession = bootSession
    self.passwordIterations = passwordIterations
    self.log = log

    do {
      tamperLog = try TamperLog(url: store.directory.appending(path: TamperLog.fileName))
    } catch {
      tamperLog = nil
      log(.storeFailed("tamper log unavailable: \(error)"))
    }
    var config = DaemonConfig()
    do {
      config = try store.loadConfig() ?? config
    } catch {
      log(.storeFailed("config unreadable, using defaults: \(error)"))
    }
    var initial = State(timeline: Timeline(rules: config.rules), config: config, lastTotalSleep: clock.totalSleep)
    var earlierBoot: SavedTimeline?
    do {
      if let saved = try store.loadTimeline() {
        if saved.bootSession == bootSession {
          initial.timeline = saved.timeline
          // Sleep while the daemon was down still counts, so catch-up starts from the saved total.
          initial.lastTotalSleep = .nanoseconds(saved.totalSleepNanoseconds)
        } else {
          earlierBoot = saved
          // Monotonic instants reset at boot, so only the penalty carries over.
          initial.timeline = Timeline(rules: config.rules, penalty: saved.timeline.penalty)
        }
      }
    } catch {
      log(.storeFailed("timeline unreadable, starting idle: \(error)"))
    }
    state = Mutex(initial)
    guard let earlierBoot else { return }
    state.withLock { state in
      if case .onBreak = earlierBoot.timeline.state { tamper(.restartDuringBreak, in: &state) }
      // Replaces the earlier boot's file, so another restart in this boot doesn't report trigger 5 again.
      saveTimeline(state)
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

  /// Sends what the daemon owes: pushes to the holder and healthchecks pings. Failed pushes wait for the next call.
  public func deliver() async {
    let (pending, config) = state.withLock { state in
      defer { state.outbox = [] }
      return (state.outbox, state.config.alerts)
    }
    var retry: [Delivery] = []
    var pingResults: [Bool] = []
    for delivery in pending {
      guard let request = delivery.request(config) else { continue }
      let sent = await send(request)
      switch delivery {
      case .push: if !sent { retry.append(delivery) }
      case .ping: pingResults.append(sent)
      case .pingStart: break
      }
    }
    state.withLock { state in
      state.outbox = Array((retry + state.outbox).suffix(Self.outboxLimit))
      for succeeded in pingResults {
        if let blocked = state.pings.result(succeeded: succeeded, online: host.online) { tamper(blocked, in: &state) }
      }
    }
  }

  private func send(_ request: URLRequest) async -> Bool {
    do {
      let status = try await http.send(request)
      if (200..<300).contains(status) { return true }
      log(.deliveryFailed("\(request.url?.host() ?? "?") answered \(status)"))
    } catch {
      log(.deliveryFailed("\(request.url?.host() ?? "?"): \(error.localizedDescription)"))
    }
    return false
  }

  public func handle(_ request: DaemonRequest, from connection: ConnectionID) -> DaemonResponse {
    state.withLock { state in
      if case .attachApp(let activity) = request {
        state.apps.insert(connection)
        state.activity = (activity, clock.now)
      }
      catchUp(&state)
      switch request {
      case .status, .attachApp:
        return .status(Status(state.timeline, at: clock.now))
      case .start(let minutes, let label):
        return start(.single(minutes: minutes, label: label), in: &state)
      case .plan(let plan):
        return start(plan, in: &state)
      case .done:
        return finish(in: &state)
      case .report(let report):
        tamper(Self.tamper(for: report), in: &state)
        return .ok
      case .settings:
        return .settings(state.config.rules)
      case .changeSetting(let name, let value, let password):
        return changeSetting(name, to: value, password: password, in: &state)
      case .setPassword(let current, let new):
        return setPassword(current: current, new: new, in: &state)
      case .setAlerts(let alerts, let password):
        return setAlerts(alerts, password: password, in: &state)
      case .authorizeUninstall(let password):
        return authorizeUninstall(password: password, in: &state)
      }
    }
  }

  /// The connection closed. If it was the app and a break is on, the lock is gone: trigger 1.
  public func disconnected(_ connection: ConnectionID) {
    state.withLock { state in
      catchUp(&state)
      guard state.apps.remove(connection) != nil, case .onBreak = state.timeline.state else { return }
      tamper(.appGoneDuringBreak, in: &state)
    }
  }

  private static func tamper(for report: AppReport) -> Tamper {
    switch report {
    case .lockEscaped(let reason): .lockEscaped(reason: reason)
    case .selfTestFailed(let failures): .selfTestFailed(failures)
    }
  }

  /// The app's last report, or nil once it's too old to trust.
  private func freshActivity(_ state: State) -> (report: Activity, at: MonotonicInstant)? {
    guard let activity = state.activity, clock.now - activity.at <= Self.activityLifetime else { return nil }
    return activity
  }

  private func catchUp(_ state: inout State) {
    let now = clock.now
    let totalSleep = clock.totalSleep
    let slept = totalSleep - state.lastTotalSleep
    state.lastTotalSleep = totalSleep
    let activity = freshActivity(state)
    let inCall = activity?.report.call.isCall ?? false
    var events: [TimelineEvent]
    let didSleep = slept >= Self.minimumSleep
    if didSleep {
      events = state.timeline.systemSlept(from: now - slept, to: now)
      state.pings.wokeUp()
    } else {
      events = state.timeline.advance(to: now, inCall: inCall)
    }
    // Calls look idle, so idle only counts with no call.
    if let activity, !inCall {
      events += state.timeline.idle(since: activity.at - .seconds(activity.report.idleSeconds), at: now)
    }
    if let activity, events.contains(where: { if case .callHoldStarted = $0 { true } else { false } }) {
      log(.callHeld(activity.report.call))
    }
    record(events, in: &state)
    // A restart replays sleep since the saved total, so an unsaved short sleep would join the next one.
    if didSleep, events.isEmpty { saveTimeline(state) }
  }

  /// Idle and active with no section: start the default section. The calendar arrives in M5, so "no event now".
  private func autoStart(_ state: inout State) {
    guard state.timeline.state == .idle, let activity = freshActivity(state), activity.report.isActive else { return }
    begin(.single(), autoStarted: true, in: &state)
  }

  private func record(_ events: [TimelineEvent], in state: inout State) {
    guard !events.isEmpty else { return }
    for event in events {
      log(.timeline(event))
      // The daemon can't draw, so a break with no app attached has no lock. Logged out, no app can run.
      if case .breakStarted = event, state.apps.isEmpty, host.userLoggedIn { tamper(.appGoneDuringBreak, in: &state) }
    }
    saveTimeline(state)
  }

  /// Logs every event; the first of a burst also adds the penalty and pushes to the holder.
  private func tamper(_ found: Tamper, in state: inout State) {
    log(.tamper(found))
    let now = clock.now
    let counted = state.lastCounted[found.trigger].map { now - $0 >= Self.tamperBurst } ?? true
    if counted {
      state.lastCounted[found.trigger] = now
      state.timeline.addTamperPenalty()
      saveTimeline(state)
    }
    let penaltyMinutes = state.timeline.penaltyMinutes
    if counted {
      state.outbox.append(
        .push(
          title: "Pomodoro tamper \(found.trigger)",
          message: "\(found.summary) Next break: +\(penaltyMinutes) min."))
    }
    do {
      try tamperLog?.append(
        TamperRecord(
          at: host.wallClock, trigger: found.trigger, detail: found.summary, counted: counted,
          penaltyMinutes: penaltyMinutes))
    } catch {
      log(.storeFailed("tamper not logged: \(error)"))
    }
  }

  private func saveTimeline(_ state: State) {
    let saved = SavedTimeline(
      bootSession: bootSession, totalSleepNanoseconds: state.lastTotalSleep.nanoseconds, timeline: state.timeline)
    do {
      try store.save(saved)
    } catch {
      log(.storeFailed("timeline not saved: \(error)"))
    }
  }

  private func start(_ plan: Plan, in state: inout State) -> DaemonResponse {
    if let refusal = begin(plan, autoStarted: false, in: &state) { return .failure(refusal) }
    return .status(Status(state.timeline, at: clock.now))
  }

  @discardableResult
  private func begin(_ plan: Plan, autoStarted: Bool, in state: inout State) -> DaemonError? {
    // Settings changed mid-section apply from the next start.
    if state.timeline.state == .idle {
      state.timeline = Timeline(rules: state.config.rules, penalty: state.timeline.penalty)
    }
    do {
      record(try state.timeline.start(plan, autoStarted: autoStarted, at: clock.now), in: &state)
      return nil
    } catch .invalidPlan(let reason) {
      return .invalidPlan(reason)
    } catch {
      return .notIdle
    }
  }

  private func finish(in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.finishSection(at: clock.now), in: &state)
    } catch {
      return .failure(.notWorking)
    }
    return .status(Status(state.timeline, at: clock.now))
  }

  private func changeSetting(_ name: String, to value: Int, password: String, in state: inout State)
    -> DaemonResponse
  {
    if let refusal = checkPassword(password, in: &state) { return .failure(refusal) }
    do {
      state.config.rules = try state.config.rules.setting(name, to: value)
    } catch {
      return .failure(.invalidSetting(error))
    }
    saveConfig(state.config)
    log(.settingChanged(name: name, value: value))
    return .settings(state.config.rules)
  }

  private func setPassword(current: String?, new: String, in state: inout State) -> DaemonResponse {
    if state.config.password != nil, let refusal = checkPassword(current ?? "", in: &state) {
      return .failure(refusal)
    }
    guard !new.isEmpty else { return .failure(.emptyPassword) }
    state.config.password = PasswordHash(password: new, iterations: passwordIterations)
    saveConfig(state.config)
    log(.passwordSet)
    return .ok
  }

  /// Sends a test push right away, so the holder sees alerts work.
  private func setAlerts(_ alerts: AlertConfig, password: String, in state: inout State) -> DaemonResponse {
    if let refusal = checkPassword(password, in: &state) { return .failure(refusal) }
    do {
      try alerts.validate()
    } catch {
      return .failure(error)
    }
    state.config.alerts = alerts
    saveConfig(state.config)
    log(.alertsSet)
    state.outbox.append(.push(title: "Pomodoro alerts on", message: "Tamper alerts for this Mac now come here."))
    return .ok
  }

  /// With no password set yet there is no holder to ask, so uninstall is allowed.
  /// The holder hears of it, so the missed pings that follow aren't a surprise.
  private func authorizeUninstall(password: String, in state: inout State) -> DaemonResponse {
    if case .onBreak = state.timeline.state { return .failure(.onBreak) }
    if state.config.password != nil, let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    log(.uninstallAuthorized)
    state.outbox.append(
      .push(title: "Pomodoro uninstall", message: "Uninstall was authorized with the settings password."))
    return .ok
  }

  /// nil when the password matches. Every third wrong guess in a row is trigger 8.
  private func checkPassword(_ password: String, in state: inout State) -> DaemonError? {
    guard let hash = state.config.password else { return .passwordNotSet }
    if hash.matches(password) {
      state.wrongPasswords = 0
      return nil
    }
    state.wrongPasswords += 1
    if state.wrongPasswords.isMultiple(of: 3) { tamper(.wrongPassword(times: state.wrongPasswords), in: &state) }
    return .wrongPassword
  }

  private func saveConfig(_ config: DaemonConfig) {
    do {
      try store.save(config)
    } catch {
      log(.storeFailed("config not saved: \(error)"))
    }
  }
}
