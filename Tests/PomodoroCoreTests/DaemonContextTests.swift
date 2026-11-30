import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonContextTests {
  @Test
  internal func contextGathersWhatAnAgentNeeds() async throws {
    let daemon = try await syncing(
      busy: #"{"status":"ok","busy":[{"start":"2027-01-15T15:00:00.000Z","end":"2027-01-15T16:00:00.000Z"}]}"#
    )
    await daemon.service.deliver()
    await onBreak(daemon, label: "Draft")
    _ = await daemon.app(.checkIn(score: 4))
    guard case .context(let context) = await daemon.cli(.context) else {
      Issue.record("expected a context")
      return
    }
    #expect(context.day == "2027-01-15")
    #expect(context.calendar == .ok)
    #expect(context.busy.count == 1)
    #expect(context.checkInZone == .rain)
    #expect(context.maxSectionMinutes == 25)
    #expect(context.calendarGapMinutes == 5)
    #expect(context.status.phase == .onBreak)
    #expect(context.history.map(\.label) == ["Draft"])
    #expect(context.history.first?.outcome == .missed)
    #expect(context.history.first?.actualMinutes == 10)
  }
}
