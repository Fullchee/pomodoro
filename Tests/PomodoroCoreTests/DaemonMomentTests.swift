import Foundation
import Testing

@testable import PomodoroCore

private let kSecondsPerHour = 3_600.0

/// The wall clock steps back over midnight while the daemon answers: the whole answer belongs to the first Day.
@Suite
internal struct DaemonMomentTests {
  private static let friday = "2027-01-15"

  /// Friday 10:00 in Toronto, one Extension spent; Thursday has none left.
  private func extended() async throws -> Harness {
    let daemon = try Harness()
    daemon.host.moveWallClock(by: 7 * kSecondsPerHour)
    let busy = BusyTimes(day: Self.friday, events: [workEvent("Meeting", from: 600, to: 660)])
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall, busy: busy))
    _ = await daemon.cli(.start(minutes: 10, label: "Draft"))
    _ = await daemon.cli(.extend)
    return daemon
  }

  /// Thursday 23:00, from the second read on.
  private func stepBackOverMidnight(_ daemon: Harness) {
    daemon.host.moveWallClockAfterNextRead(by: -11 * kSecondsPerHour)
  }

  @Test
  internal func statusBelongsToOneDay() async throws {
    let daemon = try await extended()
    stepBackOverMidnight(daemon)
    let status = await daemon.status()
    #expect(status?.extensionsLeft == 2)
    #expect(status?.canExtend == true)
    #expect(status?.calendar == .ok)
  }

  @Test
  internal func extendBelongsToOneDay() async throws {
    let daemon = try await extended()
    stepBackOverMidnight(daemon)
    guard case .status(let status) = await daemon.cli(.extend) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.extensionsLeft == 1)
    #expect(status.canExtend)
    #expect(status.calendar == .ok)
  }

  @Test
  internal func contextBelongsToOneDay() async throws {
    let daemon = try await extended()
    stepBackOverMidnight(daemon)
    guard case .context(let context) = await daemon.cli(.context) else {
      Issue.record("expected a context")
      return
    }
    #expect(context.day == Self.friday)
    #expect(context.calendar == .ok)
    #expect(context.busy.count == 1)
    #expect(context.status.extensionsLeft == 2)
    #expect(context.status.calendar == .ok)
  }

  @Test
  internal func eventsOfACatchUpKeepTheirTimes() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 10, label: "Draft"))
    daemon.fakeClock.advance(by: .seconds(700))
    stepBackOverMidnight(daemon)
    _ = await daemon.status()
    #expect(daemon.saved.journal.history.map(\.endedAt) == [minutes(10)])
  }
}
