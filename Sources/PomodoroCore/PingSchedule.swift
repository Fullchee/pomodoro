import Foundation
import Network
import Synchronization
import SystemConfiguration

/// healthchecks.io pings every 5 minutes while the app is attached, so a missing app or daemon shows as a missed ping.
internal struct PingSchedule {
  internal static let interval = Duration.minutes(intervalMinutes)
  /// One failure can be healthchecks itself; two in a row while online is a block.
  internal static let failuresForBlock = 2
  private static let intervalMinutes = 5

  private var lastPing: MonotonicInstant?
  private var woke = false
  private var failures = 0
  private var blockReported = false

  internal mutating func wokeUp() {
    woke = true
  }

  internal mutating func due(at now: MonotonicInstant, appAttached: Bool) -> [Delivery] {
    guard appAttached else {
      return []
    }
    var deliveries: [Delivery] = []
    if woke {
      deliveries.append(.pingStart)
      woke = false
    }
    if lastPing.map({ now - $0 >= Self.interval }) ?? true {
      lastPing = now
      deliveries.append(.ping)
    }
    return deliveries
  }

  /// Trigger 9 once per run of failures while online.
  ///
  /// Offline failures are expected, so they don't count.
  internal mutating func result(succeeded: Bool, online: Bool) -> Tamper? {
    if succeeded {
      failures = 0
      blockReported = false
      return nil
    }
    guard online else {
      return nil
    }
    failures += 1
    guard failures >= Self.failuresForBlock, !blockReported else {
      return nil
    }
    blockReported = true
    return .networkBlocked(failedPings: failures)
  }
}
