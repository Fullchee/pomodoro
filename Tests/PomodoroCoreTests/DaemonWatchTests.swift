import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonWatchTests {
  @Test
  internal func movingTheClockIsCaughtOnTick() throws {
    let daemon = try Harness()
    daemon.service.tick()
    daemon.host.moveWallClock(by: 3_600)
    daemon.service.tick()
    #expect(daemon.log.tampers == [.clockChanged(seconds: 3_600)])
  }

  @Test
  internal func removingTheAppIsCaughtOnTick() throws {
    let daemon = try Harness()
    daemon.host.remove(HostWatch.appFiles[0])
    daemon.service.tick()
    daemon.service.tick()
    #expect(daemon.log.tampers == [.appRemoved(path: HostWatch.appFiles[0])])
  }

  @Test
  internal func pingsWhileTheAppIsAttached() async throws {
    let daemon = try await alerting()
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(!daemon.http.urls.contains("https://hc-ping.com/uuid"))
    _ = await daemon.poll(.quiet)
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.urls.filter { $0 == "https://hc-ping.com/uuid" }.count == 1)
    daemon.fakeClock.sleep(for: .seconds(3_600))
    _ = await daemon.poll(.quiet)
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.urls.suffix(2) == ["https://hc-ping.com/uuid/start", "https://hc-ping.com/uuid"])
  }

  @Test
  internal func blockedPingsWhileOnlineAreTrigger9() async throws {
    let daemon = try await alerting()
    daemon.http.goOffline(true)
    _ = await daemon.poll(.quiet)
    for _ in 1...2 {
      daemon.service.tick()
      await daemon.service.deliver()
      daemon.fakeClock.advance(by: .seconds(300))
      _ = await daemon.poll(.quiet)
    }
    #expect(daemon.log.tampers == [.networkBlocked(failedPings: 2)])
    let failures = daemon.log.all.compactMap { if case .deliveryFailed(let detail) = $0 { detail } else { nil } }
    #expect(!failures.isEmpty)
    #expect(failures.allSatisfy { !$0.contains("uuid") })
  }

  @Test
  internal func failedPushesAreRetried() async throws {
    let http = FakeHTTP()
    http.answer(500)
    let daemon = try await alerting(http: http)
    http.answer(200)
    #expect(daemon.log.failedCalls == [.deliveryFailed("POST ntfy.sh answered 500")])
    await daemon.service.deliver()
    #expect(pushes(http) == ["Pomodoro alerts on", "Pomodoro alerts on"])
    await daemon.service.deliver()
    #expect(pushes(http).count == 2)
  }

  @Test
  internal func theRetryQueueIsBounded() async throws {
    let http = FakeHTTP()
    http.answer(500)
    let daemon = try await alerting(http: http)
    for _ in 1...120 { _ = await daemon.cli(.setAlerts(kAlerts, password: "holder")) }
    await daemon.service.deliver()
    let before = http.requests.count
    await daemon.service.deliver()
    #expect(http.requests.count - before == 100)
  }

  @Test
  internal func noURLsMeansNothingSent() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    _ = await daemon.app(.report(.lockEscaped(reason: "x")))
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.requests.isEmpty)
  }
}
