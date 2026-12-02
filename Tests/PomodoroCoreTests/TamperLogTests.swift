import Foundation
import Testing

@testable import PomodoroCore

private let kFirstRecordSeconds: TimeInterval = 1_800_000_000

private func record(_ trigger: Int, counted: Bool = true) -> TamperRecord {
  TamperRecord(
    at: Date(timeIntervalSince1970: kFirstRecordSeconds + Double(trigger)),
    trigger: trigger,
    detail: "trigger \(trigger)",
    counted: counted
  )
}

private func openLog() throws -> (TamperLog, URL) {
  let url = try temporaryDirectory().appending(path: TamperLog.fileName)
  return (try TamperLog(url: url), url)
}

internal struct TamperLogTests {
  @Test
  internal func appendsAndReadsBack() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.append(record(6, counted: false))
    #expect(try log.records() == [record(1), record(6, counted: false)])
    #expect(try log.chainIsIntact())
  }

  @Test
  internal func survivesReopening() throws {
    let (log, url) = try openLog()
    try log.append(record(4))
    let reopened = try TamperLog(url: url)
    try reopened.append(record(5))
    #expect(try reopened.records().map(\.trigger) == [4, 5])
    #expect(try reopened.chainIsIntact())
  }

  @Test
  internal func refusesUpdatesAndDeletes() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    #expect(throws: TamperLogError.self) { try log.execute("UPDATE tamper_events SET detail = 'nothing'") }
    #expect(throws: TamperLogError.self) { try log.execute("DELETE FROM tamper_events") }
    #expect(try log.records() == [record(1)])
  }

  @Test
  internal func anEditByHandBreaksTheChain() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.append(record(2))
    try log.execute("DROP TRIGGER tamper_events_no_update; UPDATE tamper_events SET detail = 'nothing' WHERE id = 1")
    #expect(try !log.chainIsIntact())
  }

  @Test
  internal func aRemovedRowBreaksTheChain() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.append(record(2))
    try log.execute("DROP TRIGGER tamper_events_no_delete; DELETE FROM tamper_events WHERE id = 1")
    #expect(try !log.chainIsIntact())
  }

  @Test
  internal func aRowWithAnOldPenaltyStillChains() throws {
    let (log, _) = try openLog()
    let at = "2027-01-15T12:00:00.000Z"
    let old = TamperRecord(at: .distantPast, trigger: 6, detail: "old", counted: true)
    let hash = TamperLog.hash(previous: "", at: at, record: old, penaltyMinutes: 15)
    try log.execute(
      """
      INSERT INTO tamper_events (at, trigger, detail, counted, penalty_minutes, prev_hash, hash) \
      VALUES ('\(at)', 6, 'old', 1, 15, '', '\(hash)')
      """
    )
    try log.append(record(1))
    #expect(try log.chainIsIntact())
  }

  @Test
  internal func aGarbledTimestampStillReads() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.execute("DROP TRIGGER tamper_events_no_update; UPDATE tamper_events SET at = 'soon'")
    #expect(try log.records().first?.at == .distantPast)
    #expect(try !log.chainIsIntact())
  }

  @Test
  internal func readableByMe() throws {
    let (_, url) = try openLog()
    let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    #expect(mode == 0o644)
  }

  @Test
  internal func unopenablePathThrows() throws {
    let url = try temporaryDirectory().appending(path: "missing/tamper.sqlite")
    #expect(throws: TamperLogError.self) { try TamperLog(url: url) }
  }

  @Test(arguments: [
    (Tamper.appGoneDuringBreak, "app-killed"), (.helperRemoved(path: "/x"), "helper-removed"),
    (.appRemoved(path: "/x"), "app-removed"), (.clockChanged(seconds: 600), "clock-changed"),
    (.timeZoneChanged(from: "A", to: "B"), "time-zone-changed"), (.restartDuringBreak, "restart-during-break"),
    (.lockEscaped(reason: "x"), "lock-escaped"), (.selfTestFailed(["x"]), "self-test-failed"),
    (.wrongPassword(times: 3), "wrong-password"), (.networkBlocked(failedPings: 2), "network-blocked"),
  ])
  internal func everyTriggerHasAJournalSlug(tamper: Tamper, slug: String) {
    #expect(tamper.slug == slug)
  }

  @Test(arguments: [
    (Tamper.appGoneDuringBreak, 1), (.helperRemoved(path: "/x"), 2), (.appRemoved(path: "/x"), 3),
    (.clockChanged(seconds: 600), 4), (.timeZoneChanged(from: "A", to: "B"), 4), (.restartDuringBreak, 5),
    (.lockEscaped(reason: "x"), 6), (.selfTestFailed(["x"]), 7), (.wrongPassword(times: 3), 8),
    (.networkBlocked(failedPings: 2), 9),
  ])
  internal func everyTriggerHasItsNumberAndASummary(tamper: Tamper, trigger: Int) {
    #expect(tamper.trigger == trigger)
    #expect(tamper.summary.hasSuffix("."))
  }
}
