import Foundation
@testable import PomodoroCore
import Testing

private func record(_ trigger: Int, counted: Bool = true) -> TamperRecord {
  TamperRecord(
    at: Date(timeIntervalSince1970: 1_800_000_000 + Double(trigger)), trigger: trigger, detail: "trigger \(trigger)",
    counted: counted, penaltyMinutes: 5 * trigger)
}

private func openLog() throws -> (TamperLog, URL) {
  let url = try temporaryDirectory().appending(path: TamperLog.fileName)
  return (try TamperLog(url: url), url)
}

struct TamperLogTests {
  @Test func appendsAndReadsBack() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.append(record(6, counted: false))
    #expect(try log.records() == [record(1), record(6, counted: false)])
    #expect(try log.chainIsIntact())
  }

  @Test func survivesReopening() throws {
    let (log, url) = try openLog()
    try log.append(record(4))
    let reopened = try TamperLog(url: url)
    try reopened.append(record(5))
    #expect(try reopened.records().map(\.trigger) == [4, 5])
    #expect(try reopened.chainIsIntact())
  }

  @Test func refusesUpdatesAndDeletes() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    #expect(throws: TamperLogError.self) { try log.execute("UPDATE tamper_events SET detail = 'nothing'") }
    #expect(throws: TamperLogError.self) { try log.execute("DELETE FROM tamper_events") }
    #expect(try log.records() == [record(1)])
  }

  @Test func anEditByHandBreaksTheChain() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.append(record(2))
    try log.execute("DROP TRIGGER tamper_events_no_update; UPDATE tamper_events SET detail = 'nothing' WHERE id = 1")
    #expect(try !log.chainIsIntact())
  }

  @Test func aRemovedRowBreaksTheChain() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.append(record(2))
    try log.execute("DROP TRIGGER tamper_events_no_delete; DELETE FROM tamper_events WHERE id = 1")
    #expect(try !log.chainIsIntact())
  }

  @Test func aGarbledTimestampStillReads() throws {
    let (log, _) = try openLog()
    try log.append(record(1))
    try log.execute("DROP TRIGGER tamper_events_no_update; UPDATE tamper_events SET at = 'soon'")
    #expect(try log.records().first?.at == .distantPast)
    #expect(try !log.chainIsIntact())
  }

  @Test func readableByMe() throws {
    let (_, url) = try openLog()
    let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    #expect(mode == 0o644)
  }

  @Test func unopenablePathThrows() throws {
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
  func everyTriggerHasAJournalSlug(tamper: Tamper, slug: String) {
    #expect(tamper.slug == slug)
  }

  @Test(arguments: [
    (Tamper.appGoneDuringBreak, 1), (.helperRemoved(path: "/x"), 2), (.appRemoved(path: "/x"), 3),
    (.clockChanged(seconds: 600), 4), (.timeZoneChanged(from: "A", to: "B"), 4), (.restartDuringBreak, 5),
    (.lockEscaped(reason: "x"), 6), (.selfTestFailed(["x"]), 7), (.wrongPassword(times: 3), 8),
    (.networkBlocked(failedPings: 2), 9),
  ])
  func everyTriggerHasItsNumberAndASummary(tamper: Tamper, trigger: Int) {
    #expect(tamper.trigger == trigger)
    #expect(tamper.summary.hasSuffix("."))
  }
}

struct AlertConfigTests {
  @Test func httpsOnly() throws {
    try AlertConfig().validate()
    try AlertConfig(ntfyURL: URL(string: "https://ntfy.sh/secret"), healthcheckURL: URL(string: "https://hc-ping.com/u"))
      .validate()
    #expect(throws: DaemonError.invalidAlertURL("http://ntfy.sh/secret")) {
      try AlertConfig(ntfyURL: URL(string: "http://ntfy.sh/secret")).validate()
    }
    #expect(throws: DaemonError.invalidAlertURL("https:secret")) {
      try AlertConfig(healthcheckURL: URL(string: "https:secret")).validate()
    }
  }

  @Test func pushIsAPostToTheTopic() throws {
    let config = AlertConfig(ntfyURL: URL(string: "https://ntfy.sh/secret"))
    let request = try #require(Delivery.push(title: "T", message: "M").request(config))
    #expect(request.httpMethod == "POST")
    #expect(request.url?.absoluteString == "https://ntfy.sh/secret")
    #expect(request.value(forHTTPHeaderField: "Title") == "T")
    #expect(request.value(forHTTPHeaderField: "Priority") == "high")
    #expect(request.httpBody == Data("M".utf8))
  }

  @Test func pingsHitTheCheck() {
    let config = AlertConfig(healthcheckURL: URL(string: "https://hc-ping.com/uuid"))
    #expect(Delivery.ping.request(config)?.url?.absoluteString == "https://hc-ping.com/uuid")
    #expect(Delivery.pingStart.request(config)?.url?.absoluteString == "https://hc-ping.com/uuid/start")
  }

  @Test func nothingToSendWithoutURLs() {
    for delivery in [Delivery.push(title: "T", message: "M"), .ping, .pingStart] {
      #expect(delivery.request(AlertConfig()) == nil)
    }
  }
}
