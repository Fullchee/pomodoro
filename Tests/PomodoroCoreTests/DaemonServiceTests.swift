import Foundation
import PomodoroCore
import Synchronization
import Testing

final class LogRecorder: Sendable {
  private let entries = Mutex<[DaemonLogEntry]>([])

  var all: [DaemonLogEntry] { entries.withLock { $0 } }
  var tampers: [Tamper] {
    all.compactMap {
      if case .tamper(let tamper) = $0 { tamper } else { nil }
    }
  }

  func record(_ entry: DaemonLogEntry) {
    entries.withLock { $0.append(entry) }
  }
}

/// A daemon wired to a fake clock, host and HTTP client, a temp directory and the in-process transport.
struct Harness {
  static let appConnection = 7
  static let cliConnection = 8

  let fakeClock: FakeClock
  let host: FakeHost
  let http: FakeHTTP
  let log = LogRecorder()
  let store: FileDaemonStore
  let service: DaemonService

  init(
    store: FileDaemonStore? = nil, bootSession: String = "boot-1", clock: FakeClock = FakeClock(),
    http: FakeHTTP = FakeHTTP()
  ) throws {
    let store = try store ?? FileDaemonStore(directory: temporaryDirectory())
    self.store = store
    fakeClock = clock
    host = FakeHost(clock: clock)
    self.http = http
    let log = log
    service = DaemonService(
      clock: clock, host: host, http: http, store: store, bootSession: bootSession, passwordIterations: 1_000,
      log: { log.record($0) })
  }

  /// The app's poll with this activity.
  func poll(idleSeconds: Int = 120, call: CallReading = .none) async -> Status? {
    if case .status(let status) = await app(.attachApp(Activity(idleSeconds: idleSeconds, call: call))) {
      status
    } else {
      nil
    }
  }

  var tamperRecords: [TamperRecord] {
    get throws { try TamperLog(url: store.directory.appending(path: TamperLog.fileName)).records() }
  }

  func cli(_ request: DaemonRequest) async -> DaemonResponse {
    await DaemonClient(transport: InProcessTransport(service: service, connection: Self.cliConnection)).send(request)
  }

  func app(_ request: DaemonRequest) async -> DaemonResponse {
    await DaemonClient(transport: InProcessTransport(service: service, connection: Self.appConnection)).send(request)
  }

  func status() async -> Status? {
    if case .status(let status) = await cli(.status) { status } else { nil }
  }
}

private let threeSections = Plan(
  task: "Write M2",
  sections: [
    PlannedSection(label: "Protocol", minutes: 20), PlannedSection(label: "Daemon", minutes: 35),
    PlannedSection(label: "CLI", minutes: 15),
  ])

struct DaemonServiceTests {
  @Test func startsIdle() async throws {
    let daemon = try Harness()
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test func startRunsOneSection() async throws {
    let daemon = try Harness()
    guard case .status(let status) = await daemon.cli(.start(minutes: 20, label: "Email")) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.phase == .working)
    #expect(status.section?.label == "Email")
    #expect(status.remainingSeconds == 1_200)
    #expect(daemon.log.all.contains(.timeline(.sectionStarted(label: "Email", minutes: 20, at: daemon.fakeClock.now))))
  }

  @Test func startWhileWorkingIsRefused() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 20, label: nil))
    #expect(await daemon.cli(.start(minutes: 20, label: nil)) == .failure(.notIdle))
  }

  @Test func planBreakingARuleIsRejectedWithTheRule() async throws {
    let daemon = try Harness()
    let plan = Plan(task: "Big", sections: [PlannedSection(label: "A", minutes: 20), PlannedSection(label: "B", minutes: 60)])
    let response = await daemon.cli(.plan(plan))
    #expect(response == .failure(.invalidPlan(.sectionTooLong(index: 1, minutes: 60))))
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test func threeSectionPlanRunsToTheEnd() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.plan(threeSections))
    let clock = daemon.fakeClock
    clock.advance(by: .seconds(20 * 60))
    #expect(await daemon.status()?.phase == .onBreak)
    clock.advance(by: .seconds(5 * 60))
    #expect(await daemon.status()?.section?.label == "Daemon")
    _ = await daemon.cli(.done)
    let afterDone = await daemon.status()
    #expect(afterDone?.section?.outcome == .done)
    #expect(afterDone?.section?.breakMinutes == 10)
    clock.advance(by: .seconds(10 * 60))
    #expect(await daemon.status()?.section?.label == "CLI")
    clock.advance(by: .seconds(15 * 60 + 5 * 60))
    #expect(await daemon.status()?.phase == .idle)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test func doneWithNoSectionIsRefused() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.done) == .failure(.notWorking))
  }

  @Test func ticksPassDeadlinesWithNoRequests() throws {
    let daemon = try Harness()
    _ = daemon.service.handle(.start(minutes: 10, label: nil), from: Harness.appConnection)
    daemon.fakeClock.advance(by: .seconds(600))
    daemon.service.tick()
    #expect(daemon.log.all.contains(.timeline(.breakStarted(length: .seconds(300), at: daemon.fakeClock.now))))
  }

  @Test func sleepAsLongAsTheBreakRestsTheSection() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Read"))
    daemon.fakeClock.advance(by: .seconds(60))
    daemon.fakeClock.sleep(for: .seconds(6 * 60))
    #expect(await daemon.status()?.phase == .idle)
    #expect(daemon.log.all.contains { if case .timeline(.sectionEnded(_, .rested, _)) = $0 { true } else { false } })
  }

  @Test func shortSleepKeepsTheSectionRunning() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Read"))
    daemon.fakeClock.sleep(for: .seconds(60))
    let status = await daemon.status()
    #expect(status?.phase == .working)
    #expect(status?.remainingSeconds == 24 * 60)
  }

  @Test func sleepDuringABreakCountsAsBreak() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    daemon.fakeClock.sleep(for: .seconds(5 * 60))
    #expect(await daemon.status()?.phase == .idle)
  }
}

struct DaemonTamperTests {
  @Test func appDroppingDuringABreakIsTrigger1() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    daemon.service.disconnected(Harness.appConnection)
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  @Test func appDroppingWhileWorkingIsFine() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    daemon.service.disconnected(Harness.appConnection)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test func cliDroppingDuringABreakIsFine() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    daemon.service.disconnected(Harness.cliConnection)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test func breakWithNoAppIsTrigger1() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  /// Logging out mid-section quits the app; the section then runs out at the login window.
  @Test func breakWhileLoggedOutIsNotTampering() async throws {
    let daemon = try Harness()
    daemon.host.setLoggedIn(false)
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    #expect(daemon.log.tampers.isEmpty)
    #expect(await daemon.status()?.phase == .onBreak)
  }

  @Test func appReportsBecomeTriggers6And7() async throws {
    let daemon = try Harness()
    #expect(await daemon.app(.report(.lockEscaped(reason: "app activated"))) == .ok)
    #expect(await daemon.app(.report(.selfTestFailed(["tap off"]))) == .ok)
    #expect(daemon.log.tampers == [.lockEscaped(reason: "app activated"), .selfTestFailed(["tap off"])])
  }
}

struct DaemonRestartTests {
  @Test func restartInTheSameBootRestoresTheSection() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 20, label: "Keep"))
    first.fakeClock.advance(by: .seconds(60))
    let second = try Harness(store: first.store, clock: first.fakeClock)
    let status = await second.status()
    #expect(status?.section?.label == "Keep")
    #expect(status?.remainingSeconds == 19 * 60)
  }

  @Test func sleepWhileTheDaemonWasDownStillCounts() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 20, label: "Keep"))
    first.fakeClock.sleep(for: .seconds(6 * 60))
    let second = try Harness(store: first.store, clock: first.fakeClock)
    #expect(await second.status()?.phase == .idle)
  }

  @Test func shortSleepsBeforeAndAfterARestartStayApart() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 25, label: "Keep"))
    first.fakeClock.sleep(for: .seconds(3 * 60))
    #expect(await first.status()?.phase == .working)
    let second = try Harness(store: first.store, clock: first.fakeClock)
    first.fakeClock.sleep(for: .seconds(3 * 60))
    #expect(await second.status()?.phase == .working)
  }

  @Test func rebootDuringABreakIsTrigger5() async throws {
    let first = try Harness()
    _ = await first.app(.attachApp(.quiet))
    _ = await first.cli(.start(minutes: 20, label: nil))
    _ = await first.cli(.done)
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(second.log.tampers == [.restartDuringBreak])
    #expect(await second.status()?.phase == .idle)
    let third = try Harness(store: first.store, bootSession: "boot-2")
    #expect(third.log.tampers.isEmpty)
  }

  @Test func rebootWhileWorkingStartsIdleQuietly() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 20, label: nil))
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(second.log.all.isEmpty)
    #expect(await second.status()?.phase == .idle)
  }

  @Test func corruptFilesFallBackAndAreLogged() async throws {
    let store = FileDaemonStore(directory: try temporaryDirectory())
    try Data("{".utf8).write(to: store.directory.appending(path: "config.json"))
    try Data("{".utf8).write(to: store.directory.appending(path: "timeline.json"))
    try Data("{".utf8).write(to: store.directory.appending(path: "journal.json"))
    let daemon = try Harness(store: store)
    let failures = daemon.log.all.filter { if case .storeFailed = $0 { true } else { false } }
    #expect(failures.count == 3)
    #expect(daemon.log.tampers == [.configLost])
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test func failedSavesAreLogged() async throws {
    let missing = FileDaemonStore(directory: try temporaryDirectory().appending(path: "gone"))
    let daemon = try Harness(store: missing)
    _ = await daemon.cli(.start(minutes: 20, label: nil))
    _ = await daemon.cli(.setPassword(current: nil, new: "pw"))
    let failures = daemon.log.all.compactMap { if case .storeFailed(let detail) = $0 { detail } else { nil } }
    #expect(failures.count == 5)
    #expect(failures.first?.hasPrefix("tamper log unavailable") == true)
    #expect(failures.contains { $0.hasPrefix("password marker not saved") })
    #expect(failures.contains { $0.hasPrefix("journal queue not saved") })
  }
}

struct DaemonSettingsTests {
  private func withPassword() async throws -> Harness {
    let daemon = try Harness()
    #expect(await daemon.cli(.setPassword(current: nil, new: "holder")) == .ok)
    return daemon
  }

  @Test func showsTheSettings() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.settings) == .settings(Rules()))
  }

  @Test func changesNeedAPasswordToExist() async throws {
    let daemon = try Harness()
    #expect(
      await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "")) == .failure(.passwordNotSet))
  }

  @Test func changeWithTheRightPassword() async throws {
    let daemon = try await withPassword()
    guard case .settings(let rules) = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "holder"))
    else {
      Issue.record("expected settings")
      return
    }
    #expect(rules.shortBreakMinutes == 6)
    #expect(try daemon.store.loadConfig()?.rules.shortBreakMinutes == 6)
    #expect(daemon.log.all.contains(.settingChanged(name: "shortBreakMinutes", value: 6)))
  }

  @Test func changeWithTheWrongPasswordIsRefused() async throws {
    let daemon = try await withPassword()
    #expect(
      await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "guess"))
        == .failure(.wrongPassword))
    #expect(await daemon.cli(.settings) == .settings(Rules()))
  }

  @Test func ruleBreakingChangeIsRefused() async throws {
    let daemon = try await withPassword()
    #expect(
      await daemon.cli(.changeSetting(name: "sectionMinutes", value: 90, password: "holder"))
        == .failure(.invalidSetting(.unknown("sectionMinutes"))))
  }

  @Test func everyThirdWrongPasswordIsTrigger8() async throws {
    let daemon = try await withPassword()
    for _ in 1...6 { _ = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "guess")) }
    #expect(daemon.log.tampers == [.wrongPassword(times: 3), .wrongPassword(times: 6)])
  }

  @Test func aRightPasswordResetsTheCount() async throws {
    let daemon = try await withPassword()
    for _ in 1...2 { _ = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "guess")) }
    _ = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "holder"))
    _ = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "guess"))
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test func passwordIsSetOnce() async throws {
    let daemon = try await withPassword()
    #expect(await daemon.cli(.setPassword(current: nil, new: "mine")) == .failure(.wrongPassword))
    #expect(await daemon.cli(.setPassword(current: "holder", new: "next")) == .ok)
    #expect(try daemon.store.loadConfig()?.password?.matches("next") == true)
    #expect(daemon.log.all.filter { $0 == .passwordSet }.count == 2)
  }

  @Test func emptyPasswordIsRefused() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.setPassword(current: nil, new: "")) == .failure(.emptyPassword))
  }

  @Test func settingsApplyFromTheNextSection() async throws {
    let daemon = try await withPassword()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 7, password: "holder"))
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.section?.breakMinutes == 5)
    daemon.fakeClock.advance(by: .seconds(300))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.section?.breakMinutes == 7)
  }
}

/// Losing config.json must not reset the password: that would let me set my own.
struct DaemonConfigLostTests {
  private static let settingsRequests: [DaemonRequest] = [
    .setPassword(current: nil, new: "mine"),
    .changeSetting(name: "breakMinutes", value: 1, password: "mine"),
    .setAlerts(AlertConfig(), password: "mine"),
    .authorizeUninstall(password: "mine"),
    .setJournal(nil, password: "mine"),
  ]

  private func storeWithPassword() async throws -> FileDaemonStore {
    let daemon = try Harness()
    #expect(await daemon.cli(.setPassword(current: nil, new: "holder")) == .ok)
    #expect(daemon.store.passwordWasSet)
    return daemon.store
  }

  @Test func deletedConfigLocksSettings() async throws {
    let store = try await storeWithPassword()
    try FileManager.default.removeItem(at: store.directory.appending(path: "config.json"))
    let daemon = try Harness(store: store)
    for request in Self.settingsRequests {
      #expect(await daemon.cli(request) == .failure(.configLost))
    }
    #expect(daemon.log.tampers == [.configLost])
    #expect(try daemon.tamperRecords.map(\.trigger) == [10])
  }

  @Test func unreadableConfigLocksSettings() async throws {
    let daemon = try Harness()
    try Data("{".utf8).write(to: daemon.store.directory.appending(path: "config.json"))
    let restarted = try Harness(store: daemon.store)
    #expect(await restarted.cli(.setPassword(current: nil, new: "mine")) == .failure(.configLost))
    #expect(restarted.log.tampers == [.configLost])
  }

  @Test func lockedSettingsStillRunTheTimer() async throws {
    let store = try await storeWithPassword()
    try FileManager.default.removeItem(at: store.directory.appending(path: "config.json"))
    let daemon = try Harness(store: store)
    #expect(await daemon.cli(.start(minutes: 20, label: nil)) != .failure(.configLost))
    #expect(await daemon.status()?.phase != .idle)
  }

  @Test func installFromBeforeTheMarkerGetsIt() async throws {
    let store = try await storeWithPassword()
    try FileManager.default.removeItem(at: store.directory.appending(path: "password-set"))
    _ = try Harness(store: store)
    #expect(store.passwordWasSet)
    try FileManager.default.removeItem(at: store.directory.appending(path: "config.json"))
    let restarted = try Harness(store: store)
    #expect(await restarted.cli(.setPassword(current: nil, new: "mine")) == .failure(.configLost))
  }

  @Test func freshInstallCanSetAPassword() async throws {
    let daemon = try Harness()
    #expect(!daemon.store.passwordWasSet)
    #expect(await daemon.cli(.setPassword(current: nil, new: "holder")) == .ok)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test func intactConfigIsNotLost() async throws {
    let store = try await storeWithPassword()
    let daemon = try Harness(store: store)
    #expect(await daemon.cli(.setPassword(current: "holder", new: "next")) == .ok)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test func configLostHasItsOwnTrigger() {
    #expect(Tamper.configLost.trigger == 10)
    #expect(Tamper.configLost.slug == "config-lost")
    #expect(DaemonError.configLost.description.contains("by hand"))
  }
}

struct DaemonUninstallTests {
  @Test func allowedWithNoPasswordSet() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.authorizeUninstall(password: "")) == .ok)
    #expect(daemon.log.all == [.uninstallAuthorized])
  }

  @Test func needsThePassword() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    #expect(await daemon.cli(.authorizeUninstall(password: "guess")) == .failure(.wrongPassword))
    #expect(await daemon.cli(.authorizeUninstall(password: "holder")) == .ok)
  }

  @Test func refusedDuringABreak() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    #expect(await daemon.cli(.authorizeUninstall(password: "")) == .failure(.onBreak))
  }
}

struct DaemonTransportTests {
  struct BrokenTransport: DaemonTransport {
    func send(_ request: Data) async throws -> Data { throw URLError(.cannotConnectToHost) }
  }

  @Test func unreachableDaemonIsAFailure() async {
    let response = await DaemonClient(transport: BrokenTransport()).send(.status)
    guard case .failure(.unreachable) = response else {
      Issue.record("expected unreachable, got \(response)")
      return
    }
  }

  @Test func unreadableRequestIsABadRequest() async throws {
    let daemon = try Harness()
    let reply = try await InProcessTransport(service: daemon.service).send(Data("nope".utf8))
    let response = try JSONDecoder().decode(DaemonResponse.self, from: reply)
    guard case .failure(.badRequest) = response else {
      Issue.record("expected badRequest, got \(response)")
      return
    }
  }

  /// A real NSXPC round trip through an anonymous listener: the same delegate and interface the daemon registers.
  @Test func xpcRoundTripAndDisconnect() async throws {
    let daemon = try Harness()
    let delegate = DaemonListenerDelegate(service: daemon.service, isLockApp: { $0 == getpid() })
    let listener = NSXPCListener.anonymous()
    listener.delegate = delegate
    listener.resume()
    defer { listener.invalidate() }

    do {
      let client = DaemonClient(transport: XPCTransport(NSXPCConnection(listenerEndpoint: listener.endpoint)))
      guard case .status(let status) = await client.send(.attachApp(.quiet)) else {
        Issue.record("expected a status over XPC")
        return
      }
      #expect(status.phase == .idle)
      _ = await daemon.cli(.start(minutes: 10, label: "Over XPC"))
      _ = await daemon.cli(.done)
      guard case .status(let onBreak) = await client.send(.status) else {
        Issue.record("expected a status over XPC")
        return
      }
      #expect(onBreak.phase == .onBreak)
      #expect(daemon.log.tampers.isEmpty)
    }
    // The client is gone, so its connection invalidates as if the app were killed.
    for _ in 0..<100 where daemon.log.tampers.isEmpty {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  /// Another process posing as the app could keep a break with no lock from being trigger 1.
  @Test func onlyTheLockAppMayAttach() async throws {
    let daemon = try Harness()
    let impostor = DaemonClient(
      transport: InProcessTransport(service: daemon.service, connection: Harness.appConnection, isLockApp: false))
    #expect(await impostor.send(.attachApp(.quiet)) == .failure(.notLockApp))
    #expect(DaemonError.notLockApp.description.contains(LockApp.executablePath))
    #expect(await impostor.send(.status) != .failure(.notLockApp))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  @Test func theXPCListenerAsksWhoIsConnecting() async throws {
    let daemon = try Harness()
    let delegate = DaemonListenerDelegate(service: daemon.service, isLockApp: { _ in false })
    let listener = NSXPCListener.anonymous()
    listener.delegate = delegate
    listener.resume()
    defer { listener.invalidate() }
    let client = DaemonClient(transport: XPCTransport(NSXPCConnection(listenerEndpoint: listener.endpoint)))
    #expect(await client.send(.attachApp(.quiet)) == .failure(.notLockApp))
  }

  @Test func onlyTheInstalledBinaryIsTheLockApp() {
    #expect(LockApp.executable(of: getpid()) != nil)
    #expect(!LockApp.isInstalledApp(getpid()))
    #expect(LockApp.executable(of: -1) == nil)
  }
}
