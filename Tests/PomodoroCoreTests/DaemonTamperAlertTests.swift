import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonTamperAlertTests {
  @Test
  internal func aTamperIsLoggedAndPushed() async throws {
    let daemon = try await alerting()
    _ = await daemon.app(.report(.lockEscaped(reason: "app activated: x")))
    let records = try daemon.tamperRecords
    #expect(records.map(\.trigger) == [6])
    #expect(records.first?.at == FakeHost.epoch)
    await daemon.service.deliver()
    #expect(pushes(daemon.http) == ["Pomodoro alerts on", "Pomodoro tamper 6"])
    let body = try #require(String(bytes: daemon.http.requests.last?.httpBody ?? Data(), encoding: .utf8))
    #expect(body == "The lock was escaped: app activated: x.")
  }

  @Test
  internal func aBurstCountsOnce() async throws {
    let daemon = try Harness()
    for _ in 1...4 { _ = await daemon.app(.report(.lockEscaped(reason: "tick"))) }
    daemon.fakeClock.advance(by: .seconds(60))
    _ = await daemon.app(.report(.lockEscaped(reason: "tick")))
    #expect(try daemon.tamperRecords.map(\.counted) == [true, false, false, false, true])
  }

  @Test
  internal func aTamperLeavesTheNextBreakAtFiveMinutes() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    for _ in 1...3 {
      _ = await daemon.app(.report(.lockEscaped(reason: "again")))
      daemon.fakeClock.advance(by: .seconds(61))
    }
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    #expect(await daemon.status()?.section?.breakMinutes == 5)
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.remainingSeconds == 300)
  }

  @Test
  internal func aRebootDuringABreakIsLogged() async throws {
    let first = try Harness()
    _ = await first.poll(.quiet)
    _ = await first.cli(.start(minutes: 10, label: "Code"))
    _ = await first.cli(.done)
    let second = try Harness(directory: first.directory, bootSession: "boot-2")
    #expect(try second.tamperRecords.map(\.trigger) == [5])
  }

  @Test
  internal func wrongPasswordsReachTheLog() async throws {
    let daemon = try await alerting()
    for _ in 1...3 { _ = await daemon.cli(.changeSetting(name: "calendarGapMinutes", value: 6, password: "guess")) }
    #expect(try daemon.tamperRecords.map(\.trigger) == [8])
  }
}
