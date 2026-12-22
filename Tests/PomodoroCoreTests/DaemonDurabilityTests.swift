import Foundation
import Synchronization
import Testing

@testable import PomodoroCore

/// Every request that changes the timeline, the config or the Journal queue is on disk when its answer comes back.
@Suite
internal struct DaemonDurabilityTests {
  @Test
  internal func aRestartedDaemonHoldsWhatEveryRequestChanged() async throws {
    let daemon = try await syncing()
    daemon.http.goOffline(true)
    _ = await daemon.poll(.quiet)
    let now = daemon.host.wallClock
    var added = DaySection.added(
      task: "",
      label: "Reading",
      startedAt: now.addingTimeInterval(-600),
      endedAt: now.addingTimeInterval(-60)
    )
    added.clientID = "s1"
    let requests: [DaemonRequest] = [
      .setIntention("Write"),
      .start(minutes: 10, label: "Code"),
      .extend,
      .done,
      .review(.yes),
      .checkIn(score: 4),
      .standupNote("Shipped it"),
      .saveSection(added),
      .deleteSection(clientID: "s1"),
      .extendBreak,
      .report(.lockEscaped(reason: "test")),
      .setPassword(current: nil, new: "holder"),
      .changeSetting(name: "calendarGapMinutes", value: 6, password: "holder"),
      .setAlerts(kAlerts, password: "holder"),
      .setJournal(nil, password: "holder"),
      .setMeetingPatterns(["Standup"], password: "holder"),
    ]
    for request in requests {
      _ = await daemon.cli(request)
      let restarted = try Harness(directory: daemon.directory, clock: daemon.fakeClock)
      #expect(saved(restarted) == saved(daemon), "\(request)")
    }
  }

  private func saved(_ daemon: Harness) -> SavedState { daemon.service.state.withLock { $0.saved } }
}
