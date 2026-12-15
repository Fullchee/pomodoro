import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonContextTests {
  @Test
  internal func contextGathersWhatAnAgentNeeds() async throws {
    let daemon = try await syncing()
    await onBreak(daemon, label: "Draft")
    _ = await daemon.app(.checkIn(score: 4))
    let busy = BusyTimes(day: "2027-01-15", events: [workEvent("Meeting", from: 60, to: 120)])
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall, busy: busy))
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
