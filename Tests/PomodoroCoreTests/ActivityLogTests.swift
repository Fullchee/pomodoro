import Foundation
import PomodoroCore
import Testing

private let kStart = MonotonicInstant(nanoseconds: 0)

internal struct ActivityLogTests {
  @Test
  internal func appendsReadableLinesAndIsReadableByMe() throws {
    let url = try temporaryDirectory().appending(path: ActivityLog.fileName)
    let log = ActivityLog(url: url)
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let length = SectionLength(minutes: 25, breakMinutes: 5)
    try log.append(.timeline(.sectionStarted(label: "Draft", length: length, at: kStart)), at: date)
    try log.append(.timeline(.breakStarted(length: Rules.breakLength, at: kStart)), at: date)
    try log.append(.tamper(.lockEscaped(reason: "app activated: x")), at: date)

    let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    #expect(lines.count == 3)
    #expect(lines[0].hasSuffix("  Section \"Draft\" started: 25 min."))
    #expect(lines[1].hasSuffix("  Break started: 5 min."))
    #expect(lines[2].hasSuffix("  Tamper 6: The lock was escaped: app activated: x."))
    #expect(lines[0].hasPrefix(date.formatted(Date.ISO8601FormatStyle(timeZone: .current))))
    let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    #expect(mode == 0o644)
  }

  @Test(arguments: [
    (DaemonLogEntry.deliveryFailed("POST ntfy.sh: offline"), "Alert not delivered: POST ntfy.sh: offline."),
    (
      .journalFailed("POST journal.example.dev: offline"),
      "Journal call didn't go through: POST journal.example.dev: offline."
    ),
    (.journalRefused("400"), "Journal refused: 400."),
    (.settingChanged(name: "warningMinutes", value: 3), "Setting warningMinutes = 3."),
    (.storeFailed("disk full"), "Store problem: disk full."),
    (.passwordSet, "Holder action: passwordSet."),
    (
      .timeline(.autoStartReplaced(label: "Auto", at: kStart)),
      "Plan replaced the auto-started section \"Auto\"."
    ),
    (.timeline(.breakEnded(at: kStart)), "Break ended."),
    (.timeline(.callHoldEnded(reason: .call, capReached: true, at: kStart)), "Call hold reached its cap."),
    (.timeline(.callHoldEnded(reason: .call, capReached: false, at: kStart)), "Call ended."),
    (.timeline(.callHoldEnded(reason: .meeting, capReached: true, at: kStart)), "Meeting hold reached its cap."),
    (.timeline(.callHoldEnded(reason: .meeting, capReached: false, at: kStart)), "Held meeting ended."),
    (
      .timeline(.callHoldStarted(label: "Draft", reason: .call, call: .zoom, at: kStart)),
      "Section \"Draft\" ran out during a call; the break waits. Mic apps: us.zoom.xos."
    ),
    (
      .timeline(.callHoldStarted(label: "Draft", reason: .meeting, call: .zoom, at: kStart)),
      "Section \"Draft\" ran out during a Held meeting; the break waits. Mic apps: us.zoom.xos."
    ),
    (
      .timeline(.callHoldStarted(label: "Draft", reason: .meeting, call: nil, at: kStart)),
      "Section \"Draft\" ran out during a Held meeting; the break waits."
    ),
    (.meetingPatternsSet(["Sprint planning", "1:1"]), "Meeting patterns set: \"Sprint planning\", \"1:1\"."),
    (.meetingPatternsSet([]), "Meeting patterns set: none."),
    (.timeline(.intentionSet("Ship it", at: kStart)), "Intention set: \"Ship it\"."),
    (.timeline(.intentionSet("Ship\nit", at: kStart)), "Intention set: \"Ship / it\"."),
    (.timeline(.relabeled(from: "A", to: "B", at: kStart)), "Section renamed from \"A\" to \"B\"."),
    (.timeline(.reviewed(label: "Draft", review: .partly, at: kStart)), "Did you do \"Draft\"? Partly."),
    (
      .timeline(.sectionEnded(label: "Draft", outcome: .missed, breakMinutes: 5, at: kStart)),
      "Section \"Draft\" ended: ran out of time."
    ),
    (.tamper(.selfTestFailed(["No screens found"])), "Tamper 7: The lock check found a problem: No screens found."),
    (
      .tamper(.networkBlocked(failedPings: 2)),
      "Tamper 9: 2 healthchecks pings didn't go through while the Mac was online."
    ),
  ])
  internal func writesEachEntryAsPlainText(entry: DaemonLogEntry, text: String) throws {
    let url = try temporaryDirectory().appending(path: ActivityLog.fileName)
    try ActivityLog(url: url).append(entry, at: Date())
    #expect(try String(contentsOf: url, encoding: .utf8).hasSuffix("  \(text)\n"))
  }

  @Test(arguments: [
    (CallReading(micInUse: false, cameraInUse: true, micApps: []), "none"),
    (CallReading(micInUse: true, cameraInUse: false, micApps: nil), "unknown"),
  ])
  internal func aHoldWithNoMicAppsToNameSaysWhy(call: CallReading, micApps: String) throws {
    let url = try temporaryDirectory().appending(path: ActivityLog.fileName)
    let hold = TimelineEvent.callHoldStarted(label: "Draft", reason: .call, call: call, at: kStart)
    try ActivityLog(url: url).append(.timeline(hold), at: Date())
    #expect(try String(contentsOf: url, encoding: .utf8).hasSuffix(" Mic apps: \(micApps).\n"))
  }

  @Test(arguments: [TimelineEvent.planStarted(task: "Spec", at: kStart), .extended(label: "Draft", at: kStart)])
  internal func anEventItsSectionsLineShowsLeavesNoLineOfItsOwn(event: TimelineEvent) throws {
    let url = try temporaryDirectory().appending(path: ActivityLog.fileName)
    try ActivityLog(url: url).append(.timeline(event), at: Date())
    #expect(!FileManager.default.fileExists(atPath: url.path))
  }

  @Test
  internal func aMissingFolderThrows() throws {
    let url = try temporaryDirectory().appending(path: "missing/\(ActivityLog.fileName)")
    #expect(throws: (any Error).self) { try ActivityLog(url: url).append(.alertsSet, at: Date()) }
  }
}
