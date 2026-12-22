import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct AlertQueueTests {
  private static let escape = Tamper.lockEscaped(reason: "app activated: x")

  private static func push(_ title: String) -> Delivery {
    .push(title: title, message: "m")
  }

  private static func pings(_ alerts: inout AlertQueue, at now: Int, appAttached: Bool = true) -> [Delivery] {
    alerts.queuePings(at: seconds(now), appAttached: appAttached)
    return alerts.takePending()
  }

  private static func pinged(_ alerts: inout AlertQueue, sent: Bool, online: Bool = true) -> [Tamper] {
    alerts.finished([(.ping, sent: sent)], online: online)
  }

  private static func counted(_ alerts: inout AlertQueue, _ found: Tamper, at now: Int) -> Bool {
    alerts.count(found, at: seconds(now))
  }

  @Test
  internal func takingThePendingDeliveriesEmptiesTheQueue() {
    var alerts = AlertQueue()
    alerts.push(title: "a", message: "m")
    alerts.push(title: "b", message: "m")
    #expect(alerts.takePending() == [Self.push("a"), Self.push("b")])
    #expect(alerts.takePending().isEmpty)
  }

  @Test
  internal func failedPushesRetryAheadOfNewerOnes() {
    var alerts = AlertQueue()
    alerts.push(title: "newer", message: "m")
    let blocked = alerts.finished(
      [(Self.push("a"), sent: false), (Self.push("b"), sent: true), (Self.push("c"), sent: false)],
      online: true
    )
    #expect(blocked.isEmpty)
    #expect(alerts.takePending() == [Self.push("a"), Self.push("c"), Self.push("newer")])
  }

  @Test
  internal func failedPingsAreNotRetried() {
    var alerts = AlertQueue()
    _ = alerts.finished([(.pingStart, sent: false), (.ping, sent: false)], online: true)
    #expect(alerts.takePending().isEmpty)
  }

  @Test
  internal func past100TheOldestPushesAreDropped() {
    var alerts = AlertQueue()
    alerts.push(title: "newest", message: "m")
    _ = alerts.finished((1...101).map { (Self.push("\($0)"), sent: false) }, online: true)
    let pending = alerts.takePending()
    #expect(pending.count == 100)
    #expect(pending.first == Self.push("3"))
    #expect(pending.last == Self.push("newest"))
  }

  @Test
  internal func aBurstOfOneTriggerCountsAndPushesOnce() {
    var alerts = AlertQueue()
    #expect(Self.counted(&alerts, Self.escape, at: 0))
    #expect(!Self.counted(&alerts, Self.escape, at: 59))
    // The minute runs from the last one that counted, not the last one seen.
    #expect(Self.counted(&alerts, Self.escape, at: 60))
    let push = Delivery.push(title: "Pomodoro tamper 6", message: "The lock was escaped: app activated: x.")
    #expect(alerts.takePending() == [push, push])
  }

  @Test
  internal func eachTriggerHasItsOwnBurst() {
    var alerts = AlertQueue()
    #expect(Self.counted(&alerts, Self.escape, at: 0))
    #expect(Self.counted(&alerts, .wrongPassword(times: 3), at: 1))
  }

  @Test
  internal func pingsOnlyWithTheAppAttached() {
    var alerts = AlertQueue()
    #expect(Self.pings(&alerts, at: 0, appAttached: false).isEmpty)
    #expect(Self.pings(&alerts, at: 0) == [.ping])
  }

  @Test
  internal func pingsEveryFiveMinutes() {
    var alerts = AlertQueue()
    #expect(Self.pings(&alerts, at: 0) == [.ping])
    #expect(Self.pings(&alerts, at: 299).isEmpty)
    #expect(Self.pings(&alerts, at: 300) == [.ping])
  }

  @Test
  internal func wakeSendsStartFirst() {
    var alerts = AlertQueue()
    _ = Self.pings(&alerts, at: 0)
    alerts.wokeUp()
    #expect(Self.pings(&alerts, at: 3_600) == [.pingStart, .ping])
    #expect(Self.pings(&alerts, at: 3_601).isEmpty)
  }

  @Test
  internal func twoFailedPingsWhileOnlineIsTrigger9Once() {
    var alerts = AlertQueue()
    #expect(Self.pinged(&alerts, sent: false).isEmpty)
    #expect(Self.pinged(&alerts, sent: false) == [.networkBlocked(failedPings: 2)])
    #expect(Self.pinged(&alerts, sent: false).isEmpty)
    #expect(Self.pinged(&alerts, sent: true).isEmpty)
    #expect(Self.pinged(&alerts, sent: false).isEmpty)
    #expect(Self.pinged(&alerts, sent: false) == [.networkBlocked(failedPings: 2)])
  }

  @Test
  internal func failedPingsWhileOfflineAreQuiet() {
    var alerts = AlertQueue()
    for _ in 1...5 { #expect(Self.pinged(&alerts, sent: false, online: false).isEmpty) }
    // Failures while offline don't count towards a block once back online.
    #expect(Self.pinged(&alerts, sent: false).isEmpty)
  }

  @Test
  internal func onlyPingsCountTowardsTrigger9() {
    var alerts = AlertQueue()
    let failed: [(Delivery, sent: Bool)] = [(Self.push("a"), sent: false), (.pingStart, sent: false)]
    #expect(alerts.finished(failed + failed, online: true).isEmpty)
  }
}
