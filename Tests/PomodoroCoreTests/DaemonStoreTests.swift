import Foundation
import Testing

@testable import PomodoroCore

internal func temporaryDirectory() throws -> URL {
  let url = FileManager.default.temporaryDirectory.appending(path: "pomodoro-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

internal struct DaemonStoreTests {
  private static let boot = "boot-1"
  private static let meetingDay = "2027-01-15"

  private let directory: URL
  private let log = LogRecorder()

  private var failures: [String] {
    log.all.compactMap { if case .storeFailed(let detail) = $0 { detail } else { nil } }
  }

  internal init() throws { directory = try temporaryDirectory() }

  @Test
  internal func aFreshInstallStartsWithDefaults() {
    let fresh = store().restore(clockSleep: .seconds(30))
    #expect(fresh == SavedState(totalSleep: .seconds(30)))
    #expect(log.all.isEmpty)
  }

  @Test
  internal func everyChangeRestoresFromPrivateFiles() throws {
    let changed = try savedState()
    #expect(store().restore(clockSleep: .zero) == changed)
    #expect(log.all.isEmpty)
    #expect(try files() == ["config.json", "journal.json", "password-set", "timeline.json"])
    for file in try files() {
      let attributes = try FileManager.default.attributesOfItem(atPath: url(file).path)
      #expect(attributes[.posixPermissions] as? Int == 0o600, "\(file)")
    }
  }

  @Test
  internal func savingWritesOnlyWhatChanged() throws {
    let before = SavedState()
    var after = before
    store().save(from: before, to: after)
    #expect(try files().isEmpty)
    after.config.meetingPatterns = ["Standup"]
    store().save(from: before, to: after)
    #expect(try files() == ["config.json"])
  }

  /// An unsaved sleep would join the next one after a restart.
  @Test(arguments: [(Duration.milliseconds(999), false), (.seconds(1), true)])
  internal func aSleepAloneSavesTheTimeline(slept: Duration, saves: Bool) throws {
    let before = SavedState()
    var after = before
    after.totalSleep = slept
    store().save(from: before, to: after)
    #expect(try files() == (saves ? ["timeline.json"] : []))
  }

  @Test
  internal func anEarlierBootsTimelineIsHandedOverUntilItIsReplaced() throws {
    let first = try savedState()
    let restored = store(boot: "boot-2").restore(clockSleep: .seconds(3))
    #expect(restored.earlierBoot == first.timeline)
    #expect(restored.timeline.state == .idle)
    #expect(restored.timeline.rules == first.config.rules)
    #expect(!restored.timeline.meetingHoldUnused(on: Self.meetingDay))
    #expect(restored.totalSleep == .seconds(3))
    // A crash before the hand-over is saved must hand it over again.
    #expect(store(boot: "boot-2").restore(clockSleep: .seconds(3)) == restored)

    var handled = restored
    handled.earlierBoot = nil
    store(boot: "boot-2").save(from: restored, to: handled)
    #expect(store(boot: "boot-2").restore(clockSleep: .zero) == handled)
  }

  @Test
  internal func aConfigGoneAfterAPasswordWasSetIsLost() throws {
    _ = try savedState()
    try FileManager.default.removeItem(at: url("config.json"))
    let restored = store().restore(clockSleep: .zero)
    #expect(restored.configLost)
    #expect(restored.config == DaemonConfig())
  }

  @Test
  internal func aConfigGoneBeforeAnyPasswordIsAFreshInstall() throws {
    var state = SavedState()
    state.config.meetingPatterns = ["Standup"]
    store().save(from: SavedState(), to: state)
    try FileManager.default.removeItem(at: url("config.json"))
    #expect(!store().restore(clockSleep: .zero).configLost)
  }

  /// Installs from before the marker existed get it on restore.
  @Test
  internal func restoringAPasswordRepairsItsMarker() throws {
    _ = try savedState()
    try FileManager.default.removeItem(at: url("password-set"))
    #expect(!store().restore(clockSleep: .zero).configLost)
    try FileManager.default.removeItem(at: url("config.json"))
    #expect(store().restore(clockSleep: .zero).configLost)
  }

  /// A marker with no saved password would lock every setting, so the config goes first.
  @Test
  internal func theConfigIsSavedBeforeThePasswordMarker() {
    var state = SavedState()
    state.config.password = PasswordHash(password: "pw", iterations: 1_000)
    let missing = FileDaemonStore(directory: directory.appending(path: "gone"), bootSession: Self.boot) { entry in
      log.record(entry)
    }
    missing.save(from: SavedState(), to: state)
    #expect(failures.map { $0.prefix { $0 != ":" } } == ["config not saved", "password marker not saved"])
  }

  @Test
  internal func unreadableFilesFallBackAndAreLogged() throws {
    for file in ["config.json", "timeline.json", "journal.json"] { try Data("{".utf8).write(to: url(file)) }
    var expected = SavedState()
    expected.configLost = true
    #expect(store().restore(clockSleep: .zero) == expected)
    #expect(failures.count == 3)
  }

  @Test
  internal func anM2ConfigKeepsItsPasswordAndGetsNoAlerts() throws {
    var config = DaemonConfig()
    config.password = PasswordHash(password: "pw", iterations: 1_000)
    var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any])
    json["alerts"] = nil
    let loaded = try JSONDecoder().decode(DaemonConfig.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(loaded.password?.matches("pw") == true)
    #expect(loaded.alerts == AlertConfig())
    #expect(loaded.journal == nil)
  }

  /// An upgrade restarts the daemon in the same boot, so a running section or break must survive it.
  @Test
  internal func anM2TimelineKeepsItsState() throws {
    let start = MonotonicInstant(nanoseconds: 0)
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 20), at: start)
    var working = try oldJSON(timeline)
    let state = try #require(working["state"] as? [String: Any])
    let workingState = try #require(state["working"] as? [String: Any])
    var active = try #require(workingState["_0"] as? [String: Any])
    // A 0.1 save has neither auto-start nor extensions.
    active["autoStarted"] = nil
    active["minutes"] = nil
    working["state"] = ["working": ["_0": active]]
    #expect(try decodeTimeline(working).state == timeline.state)

    _ = timeline.catchUp(MacReading(now: start + .seconds(20 * 60)))
    let onBreak = try decodeTimeline(try oldJSON(timeline))
    #expect(onBreak.state == timeline.state)
  }

  /// A daemon restart mid-break must keep the answers already given on the lock.
  @Test
  internal func aBreakKeepsItsIntentionAndReview() throws {
    let start = MonotonicInstant(nanoseconds: 0)
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 20), at: start)
    _ = timeline.catchUp(MacReading(now: start + .seconds(20 * 60)))
    _ = try timeline.setIntention("Edit", at: start + .seconds(21 * 60))
    _ = try timeline.review(.yes, at: start + .seconds(21 * 60))
    #expect(try JSONDecoder().decode(Timeline.self, from: JSONEncoder().encode(timeline)) == timeline)
  }

  private func oldJSON(_ timeline: Timeline) throws -> [String: Any] {
    var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(timeline)) as? [String: Any])
    // A 0.1 save still carries the tamper penalty that breaks no longer have.
    let penalty = try JSONEncoder().encode(Duration.seconds(600))
    json["penalty"] = try JSONSerialization.jsonObject(with: penalty, options: .fragmentsAllowed)
    return json
  }

  private func decodeTimeline(_ json: [String: Any]) throws -> Timeline {
    try JSONDecoder().decode(Timeline.self, from: JSONSerialization.data(withJSONObject: json))
  }

  @Test
  internal func bootSessionIsAStableUUID() {
    let session = BootSession.current()
    #expect(UUID(uuidString: session) != nil)
    #expect(BootSession.current() == session)
  }

  private func store(boot: String = Self.boot) -> FileDaemonStore {
    FileDaemonStore(directory: directory, bootSession: boot) { log.record($0) }
  }

  private func url(_ file: String) -> URL { directory.appending(path: file) }

  private func files() throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
  }

  /// Saves a change to every part of the state, and returns it.
  private func savedState() throws -> SavedState {
    var state = SavedState(totalSleep: .seconds(42))
    state.config.rules.calendarGapMinutes = 6
    state.config.password = PasswordHash(password: "pw", iterations: 1_000)
    state.config.alerts = kAlerts
    state.config.journal = kJournalConfig
    state.timeline = Timeline(rules: state.config.rules)
    let start = MonotonicInstant(nanoseconds: 9)
    _ = try state.timeline.start(.single(label: "Draft", minutes: 20), at: start)
    _ = state.timeline.catchUp(MacReading(now: start + .seconds(20 * 60), heldMeetingDay: Self.meetingDay))
    state.journal.log("break", detail: "5 min", at: Date(timeIntervalSince1970: 1_800_000_000))
    store().save(from: SavedState(), to: state)
    return state
  }
}
