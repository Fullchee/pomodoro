import Foundation
import Testing

@testable import PomodoroCore

internal let kUploadPath = "/api/pomodoro/mac"

private let kSectionMinutes = 10

private let kSectionSeconds: Int64 = 600

/// A daemon with the Journal set up.
internal func syncing() async throws -> Harness {
  let daemon = try Harness()
  _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
  #expect(await daemon.cli(.setJournal(kJournalConfig, password: "holder")) == .ok)
  return daemon
}

internal func bodies(_ http: FakeHTTP, _ path: String) throws -> [[String: Any]] {
  try http.requests(to: path).map(json)
}

/// A section that ran out, so the break lock is up with the app attached.
internal func onBreak(_ daemon: Harness) async {
  await onBreak(daemon, label: "Code")
}

internal func onBreak(_ daemon: Harness, label: String) async {
  _ = await daemon.poll(.quiet)
  _ = await daemon.cli(.start(minutes: kSectionMinutes, label: label))
  daemon.fakeClock.advance(by: .seconds(kSectionSeconds))
  _ = await daemon.poll(.quiet)
}
