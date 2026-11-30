import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct PingScheduleTests {
  @Test
  internal func pingsOnlyWithTheAppAttached() {
    var pings = PingSchedule()
    #expect(pings.due(at: seconds(0), appAttached: false).isEmpty)
    #expect(pings.due(at: seconds(0), appAttached: true) == [.ping])
  }

  @Test
  internal func everyFiveMinutes() {
    var pings = PingSchedule()
    _ = pings.due(at: seconds(0), appAttached: true)
    #expect(pings.due(at: seconds(299), appAttached: true).isEmpty)
    #expect(pings.due(at: seconds(300), appAttached: true) == [.ping])
  }

  @Test
  internal func wakeSendsStartFirst() {
    var pings = PingSchedule()
    _ = pings.due(at: seconds(0), appAttached: true)
    pings.wokeUp()
    #expect(pings.due(at: seconds(3_600), appAttached: true) == [.pingStart, .ping])
    #expect(pings.due(at: seconds(3_601), appAttached: true).isEmpty)
  }

  @Test
  internal func twoFailuresWhileOnlineIsTrigger9Once() {
    var pings = PingSchedule()
    #expect(pings.result(succeeded: false, online: true) == nil)
    #expect(pings.result(succeeded: false, online: true) == .networkBlocked(failedPings: 2))
    #expect(pings.result(succeeded: false, online: true) == nil)
    #expect(pings.result(succeeded: true, online: true) == nil)
    _ = pings.result(succeeded: false, online: true)
    #expect(pings.result(succeeded: false, online: true) == .networkBlocked(failedPings: 2))
  }

  @Test
  internal func failuresWhileOfflineAreQuiet() {
    var pings = PingSchedule()
    for _ in 1...5 { #expect(pings.result(succeeded: false, online: false) == nil) }
    // Failures while offline don't count towards a block once back online.
    #expect(pings.result(succeeded: false, online: true) == nil)
  }
}
