import Foundation
@testable import PomodoroCore
import Testing

private let alerts = AlertConfig(
  ntfyURL: URL(string: "https://ntfy.sh/secret"), healthcheckURL: URL(string: "https://hc-ping.com/uuid"))

/// A daemon with a password and alert URLs set, and the setup push already delivered.
private func alerting(http: FakeHTTP = FakeHTTP()) async throws -> Harness {
  let daemon = try Harness(http: http)
  _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
  #expect(await daemon.cli(.setAlerts(alerts, password: "holder")) == .ok)
  await daemon.service.deliver()
  return daemon
}

private func pushes(_ http: FakeHTTP) -> [String] {
  http.requests.filter { $0.url?.host() == "ntfy.sh" }.compactMap { $0.value(forHTTPHeaderField: "Title") }
}

struct DaemonAutoStartTests {
  @Test func activeWithNothingRunningStartsTheDefaultSection() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(idleSeconds: 2)
    daemon.service.tick()
    let status = await daemon.status()
    #expect(status?.phase == .working)
    #expect(status?.section?.label == Plan.untitled)
    #expect(status?.section?.minutes == Rules.defaultSectionMinutes)
    #expect(status?.section?.autoStarted == true)
    #expect(status?.canStartPlan == true)
  }

  @Test func quietOrGoneMeansNoAutoStart() async throws {
    let daemon = try Harness()
    daemon.service.tick()
    _ = await daemon.poll()
    daemon.service.tick()
    #expect(await daemon.status()?.phase == .idle)
    _ = await daemon.poll(idleSeconds: 0)
    daemon.fakeClock.advance(by: .seconds(10))
    daemon.service.tick()
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test func aPlanTakesOverInTheFirstMinutes() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(idleSeconds: 0)
    daemon.service.tick()
    daemon.fakeClock.advance(by: .seconds(120))
    guard case .status(let status) = await daemon.cli(.start(minutes: 30, label: "Real")) else {
      Issue.record("expected the plan to start")
      return
    }
    #expect(status.section?.label == "Real")
    #expect(status.remainingSeconds == 28 * 60)
    #expect(status.canStartPlan == false)
  }

  @Test func afterTheWindowAPlanWaits() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(idleSeconds: 0)
    daemon.service.tick()
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    #expect(await daemon.cli(.start(minutes: 30, label: "Late")) == .failure(.notIdle))
  }
}

struct DaemonCallTests {
  private func runningOut() async throws -> Harness {
    let daemon = try Harness()
    _ = await daemon.poll()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    return daemon
  }

  @Test func aCallDelaysTheLock() async throws {
    let daemon = try await runningOut()
    #expect(await daemon.poll(call: .zoom)?.phase == .callHold)
    #expect(daemon.log.all.contains(.callHeld(.zoom)))
    daemon.fakeClock.advance(by: .seconds(120))
    #expect(await daemon.poll(call: .zoom)?.phase == .callHold)
    let afterCall = await daemon.poll()
    #expect(afterCall?.phase == .onBreak)
    #expect(afterCall?.remainingSeconds == 300)
  }

  @Test func theCapLocksDuringACall() async throws {
    let daemon = try await runningOut()
    _ = await daemon.poll(call: .zoom)
    daemon.fakeClock.advance(by: .seconds(30 * 60))
    #expect(await daemon.poll(call: .zoom)?.phase == .onBreak)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test func dictationIsNotACall() async throws {
    let daemon = try await runningOut()
    let hex = CallReading(micInUse: true, cameraInUse: false, micApps: ["com.kitlangton.Hex"])
    #expect(await daemon.poll(call: hex)?.phase == .onBreak)
  }

  @Test func aStaleReportIsNotACall() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(call: .zoom)
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    daemon.fakeClock.advance(by: .seconds(600))
    #expect(await daemon.status()?.phase == .onBreak)
  }

  @Test func walkingAwayCountsAsABreak() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Read"))
    daemon.fakeClock.advance(by: .seconds(8 * 60))
    #expect(await daemon.poll(idleSeconds: 5 * 60)?.phase == .idle)
    #expect(daemon.log.all.contains(.timeline(.sectionEnded(label: "Read", outcome: .rested, at: MonotonicInstant(nanoseconds: 180_000_000_000)))))
  }

  @Test func idleInACallIsNotABreak() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Call"))
    daemon.fakeClock.advance(by: .seconds(8 * 60))
    #expect(await daemon.poll(idleSeconds: 7 * 60, call: .zoom)?.phase == .working)
  }
}

struct DaemonTamperPenaltyTests {
  @Test func aTamperIsLoggedPenalizedAndPushed() async throws {
    let daemon = try await alerting()
    _ = await daemon.app(.report(.lockEscaped(reason: "app activated: x")))
    #expect(await daemon.status()?.penaltyMinutes == 5)
    let records = try daemon.tamperRecords
    #expect(records.map(\.trigger) == [6])
    #expect(records.first?.penaltyMinutes == 5)
    #expect(records.first?.at == FakeHost.epoch)
    await daemon.service.deliver()
    #expect(pushes(daemon.http) == ["Pomodoro alerts on", "Pomodoro tamper 6"])
    let body = String(decoding: daemon.http.requests.last?.httpBody ?? Data(), as: UTF8.self)
    #expect(body == "The lock was escaped: app activated: x. Next break: +5 min.")
  }

  @Test func aBurstCountsOnce() async throws {
    let daemon = try Harness()
    for _ in 1...4 { _ = await daemon.app(.report(.lockEscaped(reason: "tick"))) }
    #expect(try daemon.tamperRecords.map(\.counted) == [true, false, false, false])
    #expect(await daemon.status()?.penaltyMinutes == 5)
    daemon.fakeClock.advance(by: .seconds(60))
    _ = await daemon.app(.report(.lockEscaped(reason: "tick")))
    #expect(await daemon.status()?.penaltyMinutes == 10)
  }

  @Test func theNextBreakIsLongerThenBackToNormal() async throws {
    let daemon = try Harness()
    _ = await daemon.poll()
    _ = await daemon.app(.report(.selfTestFailed(["tap off"])))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    #expect(await daemon.status()?.section?.breakMinutes == 10)
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.remainingSeconds == 600)
    daemon.fakeClock.advance(by: .seconds(600))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    #expect(await daemon.status()?.section?.breakMinutes == 5)
  }

  @Test func thePenaltyIsCapped() async throws {
    let daemon = try Harness()
    for _ in 1...8 {
      _ = await daemon.app(.report(.lockEscaped(reason: "again")))
      daemon.fakeClock.advance(by: .seconds(61))
    }
    #expect(await daemon.status()?.penaltyMinutes == 30)
  }

  @Test func aRebootDuringABreakCarriesThePenalty() async throws {
    let first = try Harness()
    _ = await first.poll()
    _ = await first.cli(.start(minutes: 10, label: nil))
    _ = await first.cli(.done)
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(await second.status()?.penaltyMinutes == 5)
    #expect(try second.tamperRecords.map(\.trigger) == [5])
  }

  @Test func aPendingPenaltySurvivesAReboot() async throws {
    let first = try Harness()
    _ = await first.app(.report(.lockEscaped(reason: "x")))
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(await second.status()?.penaltyMinutes == 5)
    #expect(second.log.tampers.isEmpty)
  }

  @Test func wrongPasswordsReachTheLog() async throws {
    let daemon = try await alerting()
    for _ in 1...3 { _ = await daemon.cli(.changeSetting(name: "shortBreakMinutes", value: 6, password: "guess")) }
    #expect(try daemon.tamperRecords.map(\.trigger) == [8])
  }
}

struct DaemonWatchTests {
  @Test func movingTheClockIsCaughtOnTick() async throws {
    let daemon = try Harness()
    daemon.service.tick()
    daemon.host.moveWallClock(by: 3_600)
    daemon.service.tick()
    #expect(daemon.log.tampers == [.clockChanged(seconds: 3_600)])
  }

  @Test func removingTheAppIsCaughtOnTick() async throws {
    let daemon = try Harness()
    daemon.host.remove(HostWatch.appFiles[0])
    daemon.service.tick()
    daemon.service.tick()
    #expect(daemon.log.tampers == [.appRemoved(path: HostWatch.appFiles[0])])
  }

  @Test func pingsWhileTheAppIsAttached() async throws {
    let daemon = try await alerting()
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(!daemon.http.urls.contains("https://hc-ping.com/uuid"))
    _ = await daemon.poll()
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.urls.filter { $0 == "https://hc-ping.com/uuid" }.count == 1)
    daemon.fakeClock.sleep(for: .seconds(3_600))
    _ = await daemon.poll()
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.urls.suffix(2) == ["https://hc-ping.com/uuid/start", "https://hc-ping.com/uuid"])
  }

  @Test func blockedPingsWhileOnlineAreTrigger9() async throws {
    let daemon = try await alerting()
    daemon.http.goOffline()
    _ = await daemon.poll()
    for _ in 1...2 {
      daemon.service.tick()
      await daemon.service.deliver()
      daemon.fakeClock.advance(by: .seconds(300))
      _ = await daemon.poll()
    }
    #expect(daemon.log.tampers == [.networkBlocked(failedPings: 2)])
    #expect(daemon.log.all.contains { if case .deliveryFailed = $0 { true } else { false } })
  }

  @Test func failedPushesAreRetried() async throws {
    let http = FakeHTTP()
    http.answer(500)
    let daemon = try await alerting(http: http)
    http.answer(200)
    await daemon.service.deliver()
    #expect(pushes(http) == ["Pomodoro alerts on", "Pomodoro alerts on"])
    await daemon.service.deliver()
    #expect(pushes(http).count == 2)
  }

  @Test func theRetryQueueIsBounded() async throws {
    let http = FakeHTTP()
    http.answer(500)
    let daemon = try await alerting(http: http)
    for _ in 1...120 { _ = await daemon.cli(.setAlerts(alerts, password: "holder")) }
    await daemon.service.deliver()
    let before = http.requests.count
    await daemon.service.deliver()
    #expect(http.requests.count - before == 100)
  }

  @Test func noURLsMeansNothingSent() async throws {
    let daemon = try Harness()
    _ = await daemon.poll()
    _ = await daemon.app(.report(.lockEscaped(reason: "x")))
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.requests.isEmpty)
  }
}

struct DaemonAlertSettingsTests {
  @Test func needsThePassword() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.setAlerts(alerts, password: "")) == .failure(.passwordNotSet))
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    #expect(await daemon.cli(.setAlerts(alerts, password: "guess")) == .failure(.wrongPassword))
  }

  @Test func refusesPlainHTTP() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    let plain = AlertConfig(ntfyURL: URL(string: "http://ntfy.sh/secret"))
    #expect(await daemon.cli(.setAlerts(plain, password: "holder")) == .failure(.invalidAlertURL("http://ntfy.sh/secret")))
  }

  @Test func savesAndSendsATestPush() async throws {
    let daemon = try await alerting()
    #expect(try daemon.store.loadConfig()?.alerts == alerts)
    #expect(daemon.log.all.contains(.alertsSet))
    #expect(pushes(daemon.http) == ["Pomodoro alerts on"])
  }

  @Test func uninstallTellsTheHolder() async throws {
    let daemon = try await alerting()
    #expect(await daemon.cli(.authorizeUninstall(password: "holder")) == .ok)
    await daemon.service.deliver()
    #expect(pushes(daemon.http).last == "Pomodoro uninstall")
  }
}
