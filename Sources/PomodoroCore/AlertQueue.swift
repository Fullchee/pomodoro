import Foundation

/// What the daemon owes the holder and healthchecks.io: which deliveries are due, which failures retry, and when a
/// Tamper or a run of failed pings is worth a push.
///
/// Send what `takePending` returns, then give every answer to `finished`.
internal struct AlertQueue {
  /// Pings every 5 minutes while the app is attached, so a missing app or daemon shows as a missed ping.
  private struct PingSchedule {
    private static let intervalMinutes = 5
    private static let interval = Duration.minutes(intervalMinutes)
    /// One failure can be healthchecks itself; two in a row while online is a block.
    private static let failuresForBlock = 2

    private var lastPing: MonotonicInstant?
    private var woke = false
    private var failures = 0
    private var blockReported = false

    mutating func wokeUp() {
      woke = true
    }

    mutating func due(at now: MonotonicInstant, appAttached: Bool) -> [Delivery] {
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
    mutating func result(succeeded: Bool, online: Bool) -> Tamper? {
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

  /// The front check can fire many times a second; repeats of one trigger this close count once.
  private static let tamperBurst = Duration.minutes(1)
  /// Pushes that keep failing are dropped past this, oldest first.
  private static let limit = 100

  private var pending: [Delivery] = []
  private var pings = PingSchedule()
  private var lastCounted: [Int: MonotonicInstant] = [:]

  internal mutating func push(title: String, message: String) {
    pending.append(.push(title: title, message: message))
  }

  /// Queues a push for the first Tamper of a burst; false for the rest, which don't count.
  internal mutating func count(_ found: Tamper, at now: MonotonicInstant) -> Bool {
    if let last = lastCounted[found.trigger], now - last < Self.tamperBurst {
      return false
    }
    lastCounted[found.trigger] = now
    push(title: "Pomodoro tamper \(found.trigger)", message: found.summary)
    return true
  }

  /// The next pings start with `/start`.
  internal mutating func wokeUp() {
    pings.wokeUp()
  }

  internal mutating func queuePings(at now: MonotonicInstant, appAttached: Bool) {
    pending += pings.due(at: now, appAttached: appAttached)
  }

  /// Empties the queue, so a delivery is never sent twice at once.
  internal mutating func takePending() -> [Delivery] {
    defer { pending = [] }
    return pending
  }

  /// Applies the answers, in the order sent: failed pushes go back ahead of newer ones, and failed pings are dropped.
  ///
  /// Returns a Tamper for each run of failed pings that means healthchecks.io is blocked.
  internal mutating func finished(_ results: [(delivery: Delivery, sent: Bool)], online: Bool) -> [Tamper] {
    var retry: [Delivery] = []
    var blocked: [Tamper] = []
    for (delivery, sent) in results {
      switch delivery {
      case .push:
        if !sent { retry.append(delivery) }

      case .ping:
        if let found = pings.result(succeeded: sent, online: online) { blocked.append(found) }

      case .pingStart:
        break
      }
    }
    pending = Array((retry + pending).suffix(Self.limit))
    return blocked
  }
}
