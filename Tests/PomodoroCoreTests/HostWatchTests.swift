import Foundation
import Testing

@testable import PomodoroCore

internal struct HostWatchTests {
  private struct Watching {
    let watch: HostWatch
    let host: FakeHost
    let clock: FakeClock
  }

  private func watching() -> Watching {
    let clock = FakeClock()
    let host = FakeHost(clock: clock)
    var watch = HostWatch()
    #expect(watch.check(host, at: clock.now).isEmpty)
    return Watching(watch: watch, host: host, clock: clock)
  }

  @Test
  internal func steadyClocksAreQuiet() {
    let setup = watching()
    var watch = setup.watch
    let host = setup.host
    let clock = setup.clock
    clock.advance(by: .seconds(3_600))
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test
  internal func sleepIsQuiet() {
    let setup = watching()
    var watch = setup.watch
    let host = setup.host
    let clock = setup.clock
    clock.sleep(for: .seconds(8 * 3_600))
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test(arguments: [(600.0, 600), (-600.0, -600)])
  internal func movingTheClockIsTrigger4(by moved: Double, reported: Int) {
    let setup = watching()
    var watch = setup.watch
    let host = setup.host
    let clock = setup.clock
    clock.advance(by: .seconds(1))
    host.moveWallClock(by: moved)
    #expect(watch.check(host, at: clock.now) == [.clockChanged(seconds: reported)])
    clock.advance(by: .seconds(1))
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test
  internal func ntpSizedCorrectionsAreQuiet() {
    let setup = watching()
    var watch = setup.watch
    let host = setup.host
    let clock = setup.clock
    host.moveWallClock(by: 90)
    #expect(watch.check(host, at: clock.now).isEmpty)
  }

  @Test
  internal func timeZoneChangeIsTrigger4() {
    let setup = watching()
    var watch = setup.watch
    let host = setup.host
    let clock = setup.clock
    host.setZone("Europe/Paris")
    #expect(watch.check(host, at: clock.now) == [.timeZoneChanged(from: "America/Toronto", to: "Europe/Paris")])
  }

  @Test
  internal func removedFilesAreReportedOnceUntilBack() {
    let setup = watching()
    var watch = setup.watch
    let host = setup.host
    let clock = setup.clock
    let plist = HostWatch.helperFiles[1]
    host.remove(plist)
    host.remove(HostWatch.appFiles[0])
    #expect(
      watch.check(host, at: clock.now) == [.helperRemoved(path: plist), .appRemoved(path: HostWatch.appFiles[0])])
    #expect(watch.check(host, at: clock.now).isEmpty)
    host.restore(plist)
    #expect(watch.check(host, at: clock.now).isEmpty)
    host.remove(plist)
    #expect(watch.check(host, at: clock.now) == [.helperRemoved(path: plist)])
  }

  @Test
  internal func systemHostReadsTheMac() {
    let host = SystemHost()
    #expect(abs(host.wallClock.timeIntervalSinceNow) < 5)
    #expect(!host.timeZone.isEmpty)
    #expect(host.fileExists("/"))
    #expect(!host.fileExists("/no/such/pomodoro/file"))
    _ = host.online
  }
}
