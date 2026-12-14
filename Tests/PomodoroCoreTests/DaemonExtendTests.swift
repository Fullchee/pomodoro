import Foundation
import PomodoroCore
import Testing

private let kSecondsPerHour = 3_600.0

internal struct DaemonExtendTests {
  /// The harness's wall clock starts Friday 03:00 in Toronto; this moves it to 10:00.
  private static func inWorkHours(store: FileDaemonStore? = nil) throws -> Harness {
    let daemon = try store.map(Harness.init(store:)) ?? Harness()
    daemon.host.moveWallClock(by: 7 * kSecondsPerHour)
    return daemon
  }

  @Test
  internal func extendingReportsTheLongerSectionAndCountsDown() async throws {
    let daemon = try Self.inWorkHours()
    _ = await daemon.cli(.start(minutes: 25, label: "Email"))
    #expect(await daemon.status()?.canExtend == true)
    guard case .status(let status) = await daemon.cli(.extend) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.section?.minutes == 55)
    #expect(status.section?.breakMinutes == Rules.breakMinutes)
    #expect(status.extensionsLeft == 2)
  }

  @Test
  internal func aFourthExtensionIsRefusedUntilTheNextWorkDay() async throws {
    let daemon = try Self.inWorkHours()
    _ = await daemon.cli(.start(minutes: 25, label: "Draft"))
    for _ in 0..<3 { _ = await daemon.cli(.extend) }
    #expect(await daemon.status()?.canExtend == false)
    #expect(await daemon.cli(.extend) == .failure(.noExtensionsLeft))
    // Monday 10:00.
    daemon.host.moveWallClock(by: 72 * kSecondsPerHour)
    #expect(await daemon.status()?.extensionsLeft == 3)
    #expect(await daemon.cli(.extend) != .failure(.noExtensionsLeft))
  }

  @Test
  internal func theDailyCountSurvivesARestart() async throws {
    let daemon = try Self.inWorkHours()
    _ = await daemon.cli(.start(minutes: 25, label: "Draft"))
    _ = await daemon.cli(.extend)
    let restarted = try Self.inWorkHours(store: daemon.store)
    #expect(await restarted.status()?.extensionsLeft == 2)
  }

  @Test
  internal func extendingOutsideTheWorkDayIsRefused() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Draft"))
    #expect(await daemon.status()?.canExtend == false)
    #expect(await daemon.cli(.extend) == .failure(.outsideWorkHours(startHour: 9, endHour: 17)))
  }

  @Test
  internal func extendingWhenIdleIsRefused() async throws {
    let daemon = try Self.inWorkHours()
    #expect(await daemon.cli(.extend) == .failure(.notWorking))
  }

  @Test
  internal func extendingABreakUnlocks() async throws {
    let daemon = try Self.inWorkHours()
    _ = await daemon.cli(.start(minutes: 25, label: "Email"))
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.phase == .onBreak)
    guard case .status(let status) = await daemon.cli(.extend) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.phase == .working)
    #expect(status.section?.label == "Email")
    #expect(status.remainingSeconds == 30 * 60)
  }
}
