import Foundation
import Synchronization
import Testing

@testable import PomodoroCore

/// Every request that changes the timeline or the Journal queue is on disk when its answer comes back.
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
    ]
    for request in requests {
      _ = await daemon.cli(request)
      let restarted = try Harness(store: daemon.store, clock: daemon.fakeClock)
      #expect(journal(restarted) == journal(daemon), "\(request)")
      #expect(timeline(restarted) == timeline(daemon), "\(request)")
    }
  }

  private func journal(_ daemon: Harness) -> JournalSync { daemon.service.state.withLock { $0.journal } }

  private func timeline(_ daemon: Harness) -> Timeline { daemon.service.state.withLock { $0.timeline } }
}
