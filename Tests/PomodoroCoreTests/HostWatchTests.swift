import Foundation
@testable import PomodoroCore
import Testing

private func seconds(_ value: Int) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(value) * 1_000_000_000)
}

struct HostWatchTests {
  private func watching() -> (HostWatch, FakeHost, FakeClock) {
    let clock = FakeClock()
    let host = FakeHost(clock: clock)
    var watch = HostWatch()
    #expect(watch.check(host, at: clock.now).isEmpty)
    return (watch, host, clock)
  }

  @Test func steadyClocksAreQuiet() {
    var (watch, host, clock) = watching()
    clock.advance(by: .seconds(3_600))
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test func sleepIsQuiet() {
    var (watch, host, clock) = watching()
    clock.sleep(for: .seconds(8 * 3_600))
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test(arguments: [(600.0, 600), (-600.0, -600)])
  func movingTheClockIsTrigger4(by moved: Double, reported: Int) {
    var (watch, host, clock) = watching()
    clock.advance(by: .seconds(1))
    host.moveWallClock(by: moved)
    #expect(watch.check(host, at: clock.now) == [.clockChanged(seconds: reported)])
    clock.advance(by: .seconds(1))
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test func ntpSizedCorrectionsAreQuiet() {
    var (watch, host, clock) = watching()
    host.moveWallClock(by: 90)
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test func timeZoneChangeIsTrigger4() {
    var (watch, host, clock) = watching()
    host.setZone("Europe/Paris")
    #expect(watch.check(host, at: clock.now) == [.timeZoneChanged(from: "America/Toronto", to: "Europe/Paris")])
  }

  @Test func removedFilesAreReportedOnceUntilBack() {
    var (watch, host, clock) = watching()
    let plist = HostWatch.helperFiles[1]
    host.remove(plist)
    host.remove(HostWatch.appFiles[0])
    #expect(watch.check(host, at: clock.now) == [.helperRemoved(path: plist), .appRemoved(path: HostWatch.appFiles[0])])
    #expect(watch.check(host, at: clock.now).isEmpty)
    host.restore(plist)
    #expect(watch.check(host, at: clock.now).isEmpty)
    host.remove(plist)
    #expect(watch.check(host, at: clock.now) == [.helperRemoved(path: plist)])
  }

  @Test func systemHostReadsTheMac() {
    let host = SystemHost()
    #expect(abs(host.wallClock.timeIntervalSinceNow) < 5)
    #expect(!host.timeZone.isEmpty)
    #expect(host.fileExists("/"))
    #expect(!host.fileExists("/no/such/pomodoro/file"))
    _ = host.online
  }
}

struct PingScheduleTests {
  @Test func pingsOnlyWithTheAppAttached() {
    var pings = PingSchedule()
    #expect(pings.due(at: seconds(0), appAttached: false).isEmpty)
    #expect(pings.due(at: seconds(0), appAttached: true) == [.ping])
  }

  @Test func everyFiveMinutes() {
    var pings = PingSchedule()
    _ = pings.due(at: seconds(0), appAttached: true)
    #expect(pings.due(at: seconds(299), appAttached: true).isEmpty)
    #expect(pings.due(at: seconds(300), appAttached: true) == [.ping])
  }

  @Test func wakeSendsStartFirst() {
    var pings = PingSchedule()
    _ = pings.due(at: seconds(0), appAttached: true)
    pings.wokeUp()
    #expect(pings.due(at: seconds(3_600), appAttached: true) == [.pingStart, .ping])
    #expect(pings.due(at: seconds(3_601), appAttached: true).isEmpty)
  }

  @Test func twoFailuresWhileOnlineIsTrigger9Once() {
    var pings = PingSchedule()
    #expect(pings.result(succeeded: false, online: true) == nil)
    #expect(pings.result(succeeded: false, online: true) == .networkBlocked(failedPings: 2))
    #expect(pings.result(succeeded: false, online: true) == nil)
    #expect(pings.result(succeeded: true, online: true) == nil)
    _ = pings.result(succeeded: false, online: true)
    #expect(pings.result(succeeded: false, online: true) == .networkBlocked(failedPings: 2))
  }

  @Test func failuresWhileOfflineAreQuiet() {
    var pings = PingSchedule()
    for _ in 1...5 { #expect(pings.result(succeeded: false, online: false) == nil) }
    // Failures while offline don't count towards a block once back online.
    #expect(pings.result(succeeded: false, online: true) == nil)
  }
}
