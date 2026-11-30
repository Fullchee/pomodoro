import Darwin
import Synchronization

/// A clock that keeps counting through sleep and tracks time spent asleep.
public protocol MonotonicClock: Sendable {
  var now: MonotonicInstant { get }
  /// Time spent asleep since boot. A rise between two reads means the Mac slept in between.
  var totalSleep: Duration { get }
}
