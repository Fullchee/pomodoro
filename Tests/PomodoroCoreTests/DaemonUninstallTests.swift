import Foundation
import PomodoroCore
import Synchronization
import Testing

@Suite
internal struct DaemonUninstallTests {
  @Test
  internal func allowedWithNoPasswordSet() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.authorizeUninstall(password: "")) == .ok)
    #expect(daemon.log.all == [.uninstallAuthorized])
  }

  @Test
  internal func needsThePassword() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    #expect(await daemon.cli(.authorizeUninstall(password: "guess")) == .failure(.wrongPassword))
    #expect(await daemon.cli(.authorizeUninstall(password: "holder")) == .ok)
  }

  @Test
  internal func refusedDuringABreak() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    #expect(await daemon.cli(.authorizeUninstall(password: "")) == .failure(.onBreak))
  }
}
