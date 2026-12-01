import Foundation
import Testing

@testable import PomodoroCore

internal func temporaryDirectory() throws -> URL {
  let url = FileManager.default.temporaryDirectory.appending(path: "pomodoro-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

internal struct DaemonStoreTests {
  @Test
  internal func missingFilesLoadAsNil() throws {
    let store = FileDaemonStore(directory: try temporaryDirectory())
    #expect(try store.loadConfig() == nil)
    #expect(try store.loadTimeline() == nil)
    #expect(try store.loadJournal() == nil)
  }

  @Test
  internal func journalQueueRoundTripsAndIsPrivate() throws {
    let store = FileDaemonStore(directory: try temporaryDirectory())
    var journal = JournalSync()
    journal.log("break", detail: "5 min", at: Date(timeIntervalSince1970: 1_800_000_000))
    try store.save(journal)
    #expect(try store.loadJournal() == journal)
    let attributes = try FileManager.default.attributesOfItem(
      atPath: store.directory.appending(path: "journal.json").path
    )
    #expect(attributes[.posixPermissions] as? Int == 0o600)
  }

  @Test
  internal func configRoundTripsAndIsPrivate() throws {
    let store = FileDaemonStore(directory: try temporaryDirectory())
    var config = DaemonConfig()
    config.rules.shortBreakMinutes = 6
    config.password = PasswordHash(password: "pw", iterations: 1_000)
    config.alerts = AlertConfig(ntfyURL: URL(string: "https://ntfy.sh/t"))
    config.journal = JournalConfig(
      baseURL: URL(string: "https://journal.example.dev")!,
      device: JournalConfig.defaultDevice,
      clientID: "id",
      clientSecret: "s"
    )
    try store.save(config)
    #expect(try store.loadConfig() == config)
    let attributes = try FileManager.default.attributesOfItem(
      atPath: store.directory.appending(path: "config.json").path
    )
    #expect(attributes[.posixPermissions] as? Int == 0o600)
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

  @Test
  internal func timelineRoundTrips() throws {
    let store = FileDaemonStore(directory: try temporaryDirectory())
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 20, label: "Draft"), at: MonotonicInstant(nanoseconds: 9))
    let saved = SavedTimeline(bootSession: "boot", totalSleepNanoseconds: 42, timeline: timeline)
    try store.save(saved)
    #expect(try store.loadTimeline() == saved)
  }

  /// An upgrade restarts the daemon in the same boot, so a running section or break must survive it.
  @Test
  internal func anM2TimelineKeepsItsState() throws {
    let start = MonotonicInstant(nanoseconds: 0)
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 20, label: "Draft"), at: start)
    #expect(try decodeTimeline(try m2JSON(timeline)).state == timeline.state)

    _ = timeline.advance(to: start + .seconds(20 * 60))
    let onBreak = try decodeTimeline(try m2JSON(timeline))
    #expect(onBreak.state == timeline.state)
    #expect(onBreak.penalty == .zero)
  }

  /// A daemon restart mid-break must keep the answers already given on the lock.
  @Test
  internal func aBreakKeepsItsIntentionAndReview() throws {
    let start = MonotonicInstant(nanoseconds: 0)
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 20, label: "Draft"), at: start)
    _ = timeline.advance(to: start + .seconds(20 * 60))
    _ = try timeline.setIntention("Edit", at: start + .seconds(21 * 60))
    _ = try timeline.review(.yes, at: start + .seconds(21 * 60))
    #expect(try JSONDecoder().decode(Timeline.self, from: JSONEncoder().encode(timeline)) == timeline)
  }

  private func m2JSON(_ timeline: Timeline) throws -> [String: Any] {
    var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(timeline)) as? [String: Any])
    json["penalty"] = nil
    let state = try #require(json["state"] as? [String: Any])
    let (phase, wrapped) = try #require(state.first)
    var payload = try #require((wrapped as? [String: Any])?["_0"] as? [String: Any])
    for key in ["autoStarted", "minutes", "penalty"] { payload[key] = nil }
    json["state"] = [phase: ["_0": payload]]
    return json
  }

  private func decodeTimeline(_ json: [String: Any]) throws -> Timeline {
    try JSONDecoder().decode(Timeline.self, from: JSONSerialization.data(withJSONObject: json))
  }

  @Test
  internal func corruptFileThrows() throws {
    let store = FileDaemonStore(directory: try temporaryDirectory())
    try Data("{".utf8).write(to: store.directory.appending(path: "config.json"))
    #expect(throws: (any Error).self) { try store.loadConfig() }
  }

  @Test
  internal func bootSessionIsAStableUUID() {
    let session = BootSession.current()
    #expect(UUID(uuidString: session) != nil)
    #expect(BootSession.current() == session)
  }
}
