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
  /// How often the calendar's busy times are re-read.
  static let busyRefresh = Duration.seconds(5 * 60)
  /// After a Journal call fails, the next pass waits this long.
  static let journalRetry = Duration.seconds(60)

  private struct State {
    var timeline: Timeline
    var config: DaemonConfig
    /// The password hash can't be trusted, so every password-guarded request is refused.
    var configLost = false
    var lastTotalSleep: Duration
    var apps: Set<ConnectionID> = []
    var wrongPasswords = 0
    var activity: (report: Activity, at: MonotonicInstant)?
    var watch = HostWatch()
    var pings = PingSchedule()
    var lastCounted: [Int: MonotonicInstant] = [:]
    var outbox: [Delivery] = []
    var journal = JournalSync()
    var busy = BusyTimes(day: "", source: .unknown)
    var busyCheckedAt: MonotonicInstant?
    var journalRetryAt: MonotonicInstant?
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
    var configReadable = true
    do {
      config = try store.loadConfig() ?? config
    } catch {
      configReadable = false
      log(.storeFailed("config unreadable, using defaults: \(error)"))
    }
    var initial = State(timeline: Timeline(rules: config.rules), config: config, lastTotalSleep: clock.totalSleep)
    initial.configLost = !configReadable || (store.passwordWasSet && config.password == nil)
    // Installs from before the marker existed, or whose marker write failed, get it now.
    do {
      initial.journal = try store.loadJournal() ?? initial.journal
    } catch {
      log(.storeFailed("journal queue unreadable, starting empty: \(error)"))
    }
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
    // Installs from before the marker existed, or whose marker write failed, get it now.
    if config.password != nil, !store.passwordWasSet { markPasswordSet() }
    state.withLock { state in
      if state.configLost { tamper(.configLost, in: &state) }
    }
    guard let earlierBoot else { return }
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

  /// Sends what the daemon owes: pushes, pings and the Journal's calls. Failed ones wait for a later call.
  public func deliver() async {
    await deliverAlerts()
    await syncJournal()
  }

  private func deliverAlerts() async {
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
    await fetch(request)?.succeeded ?? false
  }

  /// nil when the request never got an answer. Logs every failure.
  private func fetch(_ request: URLRequest) async -> HTTPResponse? {
    let target = "\(request.httpMethod ?? "GET") \(request.url?.host() ?? "?")\(request.url?.path() ?? "")"
    do {
      let response = try await http.send(request)
      if !response.succeeded { log(.deliveryFailed("\(target) answered \(response.status)")) }
      return response
    } catch {
      log(.deliveryFailed("\(target): \(error.localizedDescription)"))
      return nil
    }
  }

  /// One pass over the Journal: the busy times when due, then every queued call in order.
  /// A call with no answer, or a 401, 403 or 5xx, stops the pass and backs off.
  private func syncJournal() async {
    let pass: (calls: [JournalCall], config: JournalConfig)? = state.withLock { state in
      let now = clock.now
      guard let config = state.config.journal, state.journalRetryAt.map({ now >= $0 }) ?? true else { return nil }
      let wall = host.wallClock
      var calls = state.journal.due(at: wall)
      let today = JournalDay.of(wall)
      if state.busy.day != today || state.busyCheckedAt.map({ now - $0 >= Self.busyRefresh }) ?? true {
        state.busyCheckedAt = now
        calls.insert(.busy(day: today), at: 0)
      }
      return (calls, config)
    }
    guard let pass else { return }
    for call in pass.calls {
      let response = await fetch(call.request(pass.config))
      let keepGoing = state.withLock { state in
        finished(call, response, in: &state)
      }
      if !keepGoing { return }
    }
  }

  /// Applies one Journal answer; false when the pass should stop and retry later.
  private func finished(_ call: JournalCall, _ response: HTTPResponse?, in state: inout State) -> Bool {
    let result: JournalSync.Result
    switch response?.status {
    case nil: result = .retry
    case let status? where (200..<300).contains(status): result = .sent
    case 409 where { if case .claim = call { true } else { false } }():
      log(.journalRefused("the shared timeline belongs to another device; this section stays a log entry"))
      result = .sent
    case 400: result = .rejected
    default: result = .retry
    }
    if case .busy(let day) = call {
      switch result {
      case .sent:
        state.busy = response.flatMap { JournalCall.decodeBusy($0.body, day: day) } ?? BusyTimes(day: day, source: .unknown)
      case .rejected, .retry:
        // The offline default: no event. Keep busy times read earlier today.
        if state.busy.day != day { state.busy = BusyTimes(day: day, source: .unknown) }
      }
    }
    if result == .rejected { log(.journalRefused("\(call) refused with 400")) }
    state.journal.finished(call, result)
    saveJournal(state)
    guard result == .retry else { return true }
    state.journalRetryAt = clock.now + Self.journalRetry
    return false
  }

  public func handle(_ request: DaemonRequest, from connection: ConnectionID) -> DaemonResponse {
    state.withLock { state in
      if case .attachApp(let activity) = request {
        state.apps.insert(connection)
        state.activity = (activity, clock.now)
      }
      catchUp(&state)
      if state.configLost, request.changesSettings { return .failure(.configLost) }
      switch request {
      case .status, .attachApp:
        return .status(status(state))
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
      case .setJournal(let journal, let password):
        return setJournal(journal, password: password, in: &state)
      case .checkIn(let score):
        return checkIn(score: score, in: &state)
      case .skipCheckIn:
        return skipCheckIn(in: &state)
      case .context:
        return .context(context(state))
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

  /// Idle and active with no event now: start the default section, capped on a Storm or Rain Day and clipped to
  /// end before the next event. Unknown busy times mean no event.
  private func autoStart(_ state: inout State) {
    guard state.timeline.state == .idle, let activity = freshActivity(state), activity.report.isActive else { return }
    let wall = host.wallClock
    let base = min(Rules.defaultSectionMinutes, state.config.rules.maxSectionMinutes(zone: zone(state)))
    guard
      let minutes = state.busy.autoStartMinutes(at: wall, base: base, gapMinutes: state.config.rules.calendarGapMinutes)
    else { return }
    begin(.single(minutes: minutes), autoStarted: true, in: &state)
  }

  private func zone(_ state: State) -> CheckInZone? {
    state.journal.zone(on: JournalDay.of(host.wallClock))
  }

  private func record(_ events: [TimelineEvent], autoStarted: Bool = false, in state: inout State) {
    guard !events.isEmpty else { return }
    for event in events {
      log(.timeline(event))
      // The daemon can't draw, so a break with no app attached has no lock. Logged out, no app can run.
      if case .breakStarted = event, state.apps.isEmpty, host.userLoggedIn { tamper(.appGoneDuringBreak, in: &state) }
      journal(event, autoStarted: autoStarted, in: &state)
    }
    saveTimeline(state)
    saveJournal(state)
  }

  /// Monotonic instants become wall-clock ones for the Journal, measured back from now.
  private func wall(_ instant: MonotonicInstant) -> Date {
    host.wallClock.addingTimeInterval(Double((instant - clock.now).nanoseconds) / 1e9)
  }

  private func journal(_ event: TimelineEvent, autoStarted: Bool, in state: inout State) {
    switch event {
    case .sectionStarted(let label, let minutes, let at):
      let breakLength = state.timeline.breakLength(afterSectionMinutes: minutes)
      state.journal.sectionStarted(
        label: label, minutes: minutes, breakMinutes: Display.wholeSeconds(breakLength) / 60,
        autoStarted: autoStarted, at: wall(at))
    case .sectionEnded(_, let outcome, let at):
      state.journal.sectionEnded(outcome: outcome, at: wall(at))
    case .autoStartReplaced(_, let at):
      state.journal.openSectionReplaced(at: wall(at))
    case .callHoldStarted(let label, let at):
      let call = freshActivity(state)?.report.call
      let apps = call?.micApps.map { $0.isEmpty ? "none" : $0.joined(separator: ", ") } ?? "unknown"
      let camera = call?.cameraInUse == true ? ", camera on" : ""
      state.journal.log("call-hold", detail: "\(label). Mic apps: \(apps)\(camera)", at: wall(at))
    case .callHoldEnded(let capReached, let at):
      state.journal.log("call-hold-ended", detail: capReached ? "cap reached" : "call ended", at: wall(at))
    case .breakStarted(let length, let at):
      state.journal.log("break", detail: "\(Display.wholeSeconds(length) / 60) min", at: wall(at))
    case .breakEnded:
      break
    }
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
      state.outbox.append(
        .push(
          title: "Pomodoro tamper \(found.trigger)",
          message: "\(found.summary) Next break: +\(state.timeline.penaltyMinutes) min."))
      state.journal.log("tamper-\(found.slug)", detail: found.summary, at: host.wallClock)
      saveJournal(state)
    }
    do {
      try tamperLog?.append(
        TamperRecord(
          at: host.wallClock, trigger: found.trigger, detail: found.summary, counted: counted,
          penaltyMinutes: state.timeline.penaltyMinutes))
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

  private func saveJournal(_ state: State) {
    do {
      try store.save(state.journal)
    } catch {
      log(.storeFailed("journal queue not saved: \(error)"))
    }
  }

  private func status(_ state: State) -> Status {
    var status = Status(state.timeline, at: clock.now)
    status.checkInDue = checkInDue(state)
    return status
  }

  /// On the break lock, with the Journal set up, at most once per interval.
  private func checkInDue(_ state: State) -> Bool {
    guard state.config.journal != nil, case .onBreak = state.timeline.state else { return false }
    return state.journal.checkInDue(at: host.wallClock, intervalHours: state.config.rules.checkInIntervalHours)
  }

  private func start(_ plan: Plan, in state: inout State) -> DaemonResponse {
    if let refusal = begin(plan, autoStarted: false, in: &state) { return .failure(refusal) }
    return .status(status(state))
  }

  @discardableResult
  private func begin(_ plan: Plan, autoStarted: Bool, in state: inout State) -> DaemonError? {
    // Settings changed mid-section apply from the next start.
    if state.timeline.state == .idle {
      state.timeline = Timeline(rules: state.config.rules, penalty: state.timeline.penalty)
    }
    // Only a plan that could start otherwise hears about the cap, so "not idle" and fixed rules come first.
    let cap = state.config.rules.maxSectionMinutes(zone: zone(state))
    if !autoStarted, state.timeline.canStartPlan(at: clock.now), (try? plan.validate()) != nil {
      do {
        try plan.validate(stormOrRainCap: cap)
      } catch {
        return .invalidPlan(error)
      }
    }
    do {
      let events = try state.timeline.start(plan, autoStarted: autoStarted, at: clock.now)
      state.journal.planStarted(task: plan.task)
      record(events, autoStarted: autoStarted, in: &state)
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
    return .status(status(state))
  }

  /// Answers the lock screen's picker. `doing` is the label of the section the break follows.
  private func checkIn(score: Int, in state: inout State) -> DaemonResponse {
    guard CheckInZone(score: score) != nil else { return .failure(.invalidScore(score)) }
    guard checkInDue(state), case .onBreak(let rest) = state.timeline.state else { return .failure(.checkInNotDue) }
    state.journal.checkIn(score: score, doing: rest.section.label, at: host.wallClock)
    saveJournal(state)
    return .status(status(state))
  }

  private func skipCheckIn(in state: inout State) -> DaemonResponse {
    guard checkInDue(state) else { return .failure(.checkInNotDue) }
    state.journal.skipCheckIn(at: host.wallClock)
    saveJournal(state)
    return .status(status(state))
  }

  private func context(_ state: State) -> PlanContext {
    PlanContext(
      now: host.wallClock, busy: state.busy, zone: zone(state), rules: state.config.rules, status: status(state),
      history: state.journal.history)
  }

  /// nil turns sync off. Queued uploads stay for when it's back on.
  private func setJournal(_ journal: JournalConfig?, password: String, in state: inout State) -> DaemonResponse {
    if let refusal = checkPassword(password, in: &state) { return .failure(refusal) }
    do {
      try journal?.validate()
    } catch {
      return .failure(error)
    }
    state.config.journal = journal
    state.journalRetryAt = nil
    state.busyCheckedAt = nil
    saveConfig(state.config)
    log(.journalSet)
    return .ok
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
    markPasswordSet()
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

  private func markPasswordSet() {
    do {
      try store.markPasswordSet()
    } catch {
      log(.storeFailed("password marker not saved: \(error)"))
    }
  }

  private func saveConfig(_ config: DaemonConfig) {
    do {
      try store.save(config)
    } catch {
      log(.storeFailed("config not saved: \(error)"))
    }
  }
}

extension DaemonRequest {
  /// Requests the settings password guards, or would set it.
  fileprivate var changesSettings: Bool {
    switch self {
    case .changeSetting, .setPassword, .setAlerts, .authorizeUninstall, .setJournal: true
    default: false
    }
  }
}
