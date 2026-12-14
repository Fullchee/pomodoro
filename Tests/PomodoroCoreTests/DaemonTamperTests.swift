import Foundation
import PomodoroCore
import Synchronization
import Testing

@Suite
internal struct DaemonTamperTests {
  @Test
  internal func appDroppingDuringABreakIsTrigger1() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    daemon.service.disconnected(Harness.appConnection)
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  @Test
  internal func appDroppingWhileWorkingIsFine() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.service.disconnected(Harness.appConnection)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test
  internal func cliDroppingDuringABreakIsFine() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    daemon.service.disconnected(Harness.cliConnection)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test
  internal func breakWithNoAppIsTrigger1() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  /// Logging out mid-section quits the app; the section then runs out at the login window.
  @Test
  internal func breakWhileLoggedOutIsNotTampering() async throws {
    let daemon = try Harness()
    daemon.host.setLoggedIn(false)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    #expect(daemon.log.tampers.isEmpty)
    #expect(await daemon.status()?.phase == .onBreak)
  }

  @Test
  internal func appReportsBecomeTriggers6And7() async throws {
    let daemon = try Harness()
    #expect(await daemon.app(.report(.lockEscaped(reason: "app activated"))) == .ok)
    #expect(await daemon.app(.report(.selfTestFailed(["tap off"]))) == .ok)
    #expect(daemon.log.tampers == [.lockEscaped(reason: "app activated"), .selfTestFailed(["tap off"])])
  }
}
