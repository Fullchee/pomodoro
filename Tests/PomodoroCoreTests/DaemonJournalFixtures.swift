import Foundation
import Testing

@testable import PomodoroCore

internal let kBusyPath = "/api/plan/busy/mac"

internal let kUploadPath = "/api/pomodoro/mac"

internal let kEmptyCalendar = #"{"status":"ok","busy":[]}"#

private let kOKStatus = 200

private let kSectionMinutes = 10

private let kSectionSeconds: Int64 = 600

/// A daemon with the Journal set up and an empty calendar.
internal func syncing() async throws -> Harness {
  try await syncing(busy: kEmptyCalendar)
}

/// A daemon with the Journal set up and the calendar answering `busy`.
internal func syncing(busy: String) async throws -> Harness {
  let daemon = try Harness()
  daemon.http.route(kBusyPath, status: kOKStatus, body: busy)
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
