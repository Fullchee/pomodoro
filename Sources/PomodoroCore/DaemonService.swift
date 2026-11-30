import Synchronization

/// `pomodorod`'s logic, free of XPC so contract tests drive it with a fake clock and transport.
/// It is the only writer of the timeline.
public final class DaemonService: Sendable {
  public typealias ConnectionID = Int

  /// Sleep shorter than this is read noise between the two mach clocks.
  static let minimumSleep = Duration.seconds(1)

  private struct State {
    var timeline: Timeline
    var config: DaemonConfig
    var lastTotalSleep: Duration
    var apps: Set<ConnectionID> = []
    var wrongPasswords = 0
  }

  private let clock: any MonotonicClock
  private let store: FileDaemonStore
  private let bootSession: String
  private let passwordIterations: Int
  private let log: @Sendable (DaemonLogEntry) -> Void
  private let state: Mutex<State>

  public init(
    clock: any MonotonicClock, store: FileDaemonStore, bootSession: String,
    passwordIterations: Int = PasswordHash.defaultIterations, log: @escaping @Sendable (DaemonLogEntry) -> Void
  ) {
    self.clock = clock
    self.store = store
    self.bootSession = bootSession
    self.passwordIterations = passwordIterations
    self.log = log

    var config = DaemonConfig()
    do {
      config = try store.loadConfig() ?? config
    } catch {
      log(.storeFailed("config unreadable, using defaults: \(error)"))
    }
    var initial = State(timeline: Timeline(rules: config.rules), config: config, lastTotalSleep: clock.totalSleep)
    var fromEarlierBoot = false
    do {
      if let saved = try store.loadTimeline() {
        fromEarlierBoot = !Self.restore(saved, into: &initial, bootSession: bootSession, log: log)
      }
    } catch {
      log(.storeFailed("timeline unreadable, starting idle: \(error)"))
    }
    state = Mutex(initial)
    // Replaces the earlier boot's file, so another restart in this boot doesn't report trigger 5 again.
    if fromEarlierBoot { saveTimeline(initial) }
  }

  /// false when the saved timeline is from an earlier boot and so can't be restored.
  private static func restore(
    _ saved: SavedTimeline, into state: inout State, bootSession: String, log: (DaemonLogEntry) -> Void
  ) -> Bool {
    guard saved.bootSession == bootSession else {
      if case .onBreak = saved.timeline.state { log(.tamper(.restartDuringBreak)) }
      return false
    }
    state.timeline = saved.timeline
    // Sleep while the daemon was down still counts, so catch-up starts from the saved total.
    state.lastTotalSleep = .nanoseconds(saved.totalSleepNanoseconds)
    return true
  }

  /// Called every second, so deadlines pass even with no client connected.
  public func tick() {
    state.withLock { catchUp(&$0) }
  }

  public func handle(_ request: DaemonRequest, from connection: ConnectionID) -> DaemonResponse {
    state.withLock { state in
      catchUp(&state)
      switch request {
      case .status:
        return .status(Status(state.timeline, at: clock.now))
      case .attachApp:
        state.apps.insert(connection)
        return .status(Status(state.timeline, at: clock.now))
      case .start(let minutes, let label):
        return start(.single(minutes: minutes, label: label), in: &state)
      case .plan(let plan):
        return start(plan, in: &state)
      case .done:
        return finish(in: &state)
      case .report(let report):
        log(.tamper(Self.tamper(for: report)))
        return .ok
      case .settings:
        return .settings(state.config.rules)
      case .changeSetting(let name, let value, let password):
        return changeSetting(name, to: value, password: password, in: &state)
      case .setPassword(let current, let new):
        return setPassword(current: current, new: new, in: &state)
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
      log(.tamper(.appGoneDuringBreak))
    }
  }

  private static func tamper(for report: AppReport) -> Tamper {
    switch report {
    case .lockEscaped(let reason): .lockEscaped(reason: reason)
    case .selfTestFailed(let failures): .selfTestFailed(failures)
    }
  }

  private func catchUp(_ state: inout State) {
    let now = clock.now
    let totalSleep = clock.totalSleep
    let slept = totalSleep - state.lastTotalSleep
    state.lastTotalSleep = totalSleep
    guard slept >= Self.minimumSleep else { return record(state.timeline.advance(to: now), in: &state) }
    let events = state.timeline.systemSlept(from: now - slept, to: now)
    record(events, in: &state)
    // A restart replays sleep since the saved total, so an unsaved short sleep would join the next one.
    if events.isEmpty { saveTimeline(state) }
  }

  private func record(_ events: [TimelineEvent], in state: inout State) {
    guard !events.isEmpty else { return }
    for event in events {
      log(.timeline(event))
      // The daemon can't draw, so a break with no app attached has no lock.
      if case .breakStarted = event, state.apps.isEmpty { log(.tamper(.appGoneDuringBreak)) }
    }
    saveTimeline(state)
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
    // Settings changed mid-section apply from the next start.
    if state.timeline.state == .idle { state.timeline = Timeline(rules: state.config.rules) }
    do {
      record(try state.timeline.start(plan, at: clock.now), in: &state)
    } catch .invalidPlan(let reason) {
      return .failure(.invalidPlan(reason))
    } catch {
      return .failure(.notIdle)
    }
    return .status(Status(state.timeline, at: clock.now))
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

  /// With no password set yet there is no holder to ask, so uninstall is allowed.
  private func authorizeUninstall(password: String, in state: inout State) -> DaemonResponse {
    if case .onBreak = state.timeline.state { return .failure(.onBreak) }
    if state.config.password != nil, let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    log(.uninstallAuthorized)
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
    if state.wrongPasswords.isMultiple(of: 3) { log(.tamper(.wrongPassword(times: state.wrongPasswords))) }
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
