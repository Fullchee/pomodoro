import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonAlertSettingsTests {
  @Test
  internal func needsThePassword() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.setAlerts(kAlerts, password: "")) == .failure(.passwordNotSet))
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    #expect(await daemon.cli(.setAlerts(kAlerts, password: "guess")) == .failure(.wrongPassword))
  }

  @Test
  internal func refusesPlainHTTP() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    let plain = AlertConfig(ntfyURL: URL(string: "http://ntfy.sh/secret"))
    #expect(
      await daemon.cli(.setAlerts(plain, password: "holder")) == .failure(.invalidAlertURL("http://ntfy.sh/secret")))
  }

  @Test
  internal func savesAndSendsATestPush() async throws {
    let daemon = try await alerting()
    #expect(try daemon.store.loadConfig()?.alerts == kAlerts)
    #expect(daemon.log.all.contains(.alertsSet))
    #expect(pushes(daemon.http) == ["Pomodoro alerts on"])
  }

  @Test
  internal func uninstallTellsTheHolder() async throws {
    let daemon = try await alerting()
    #expect(await daemon.cli(.authorizeUninstall(password: "holder")) == .ok)
    await daemon.service.deliver()
    #expect(pushes(daemon.http).last == "Pomodoro uninstall")
  }
}
