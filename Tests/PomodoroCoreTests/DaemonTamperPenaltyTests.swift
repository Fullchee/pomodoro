import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonTamperPenaltyTests {
  @Test
  internal func aTamperIsLoggedPenalizedAndPushed() async throws {
    let daemon = try await alerting()
    _ = await daemon.app(.report(.lockEscaped(reason: "app activated: x")))
    #expect(await daemon.status()?.penaltyMinutes == 5)
    let records = try daemon.tamperRecords
    #expect(records.map(\.trigger) == [6])
    #expect(records.first?.penaltyMinutes == 5)
    #expect(records.first?.at == FakeHost.epoch)
    await daemon.service.deliver()
    #expect(pushes(daemon.http) == ["Pomodoro alerts on", "Pomodoro tamper 6"])
    let body = try #require(String(bytes: daemon.http.requests.last?.httpBody ?? Data(), encoding: .utf8))
    #expect(body == "The lock was escaped: app activated: x. Next break: +5 min.")
  }

  @Test
  internal func aBurstCountsOnce() async throws {
    let daemon = try Harness()
    for _ in 1...4 { _ = await daemon.app(.report(.lockEscaped(reason: "tick"))) }
    #expect(try daemon.tamperRecords.map(\.counted) == [true, false, false, false])
    #expect(await daemon.status()?.penaltyMinutes == 5)
    daemon.fakeClock.advance(by: .seconds(60))
    _ = await daemon.app(.report(.lockEscaped(reason: "tick")))
    #expect(await daemon.status()?.penaltyMinutes == 10)
  }

  @Test
  internal func theNextBreakIsLongerThenBackToNormal() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    _ = await daemon.app(.report(.selfTestFailed(["tap off"])))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    #expect(await daemon.status()?.section?.breakMinutes == 10)
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.remainingSeconds == 600)
    _ = await daemon.app(.setIntention("Next"))
    daemon.fakeClock.advance(by: .seconds(600))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    #expect(await daemon.status()?.section?.breakMinutes == 5)
  }

  @Test
  internal func thePenaltyIsCapped() async throws {
    let daemon = try Harness()
    for _ in 1...8 {
      _ = await daemon.app(.report(.lockEscaped(reason: "again")))
      daemon.fakeClock.advance(by: .seconds(61))
    }
    #expect(await daemon.status()?.penaltyMinutes == 30)
  }

  @Test
  internal func aRebootDuringABreakCarriesThePenalty() async throws {
    let first = try Harness()
    _ = await first.poll(.quiet)
    _ = await first.cli(.start(minutes: 10, label: nil))
    _ = await first.cli(.done)
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(await second.status()?.penaltyMinutes == 5)
    #expect(try second.tamperRecords.map(\.trigger) == [5])
  }

  @Test
  internal func aPendingPenaltySurvivesAReboot() async throws {
    let first = try Harness()
    _ = await first.app(.report(.lockEscaped(reason: "x")))
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(await second.status()?.penaltyMinutes == 5)
    #expect(second.log.tampers.isEmpty)
  }

  @Test
  internal func wrongPasswordsReachTheLog() async throws {
    let daemon = try await alerting()
    for _ in 1...3 { _ = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "guess")) }
    #expect(try daemon.tamperRecords.map(\.trigger) == [8])
  }
}
