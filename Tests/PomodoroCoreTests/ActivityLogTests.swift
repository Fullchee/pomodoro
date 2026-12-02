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
    try log.append(.timeline(.sectionStarted(label: "Draft", minutes: 25, at: kStart)), at: date)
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

  @Test
  internal func aMissingFolderThrows() throws {
    let url = try temporaryDirectory().appending(path: "missing/\(ActivityLog.fileName)")
    #expect(throws: (any Error).self) { try ActivityLog(url: url).append(.alertsSet, at: Date()) }
  }
}
