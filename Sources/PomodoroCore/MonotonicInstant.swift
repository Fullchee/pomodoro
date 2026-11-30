import Darwin
import Synchronization

/// A point on a clock that keeps counting through sleep and ignores wall-clock changes.
public struct MonotonicInstant: Codable, Comparable, Hashable, Sendable {
  /// Nanoseconds since the clock's zero.
  public var nanoseconds: Int64

  /// Creates an instant from nanoseconds.
  public init(nanoseconds: Int64) {
    self.nanoseconds = nanoseconds
  }

  /// Orders instants by time.
  public static func < (lhs: Self, rhs: Self) -> Bool {
    lhs.nanoseconds < rhs.nanoseconds
  }

  /// The instant a duration later.
  public static func + (lhs: Self, rhs: Duration) -> Self {
    Self(nanoseconds: lhs.nanoseconds + rhs.nanoseconds)
  }

  /// Moves an instant a duration later.
  public static func += (lhs: inout Self, rhs: Duration) {
    lhs = lhs + rhs
  }

  /// The instant a duration earlier.
  public static func - (lhs: Self, rhs: Duration) -> Self {
    Self(nanoseconds: lhs.nanoseconds - rhs.nanoseconds)
  }

  /// The time between two instants.
  public static func - (lhs: Self, rhs: Self) -> Duration {
    .nanoseconds(lhs.nanoseconds - rhs.nanoseconds)
  }
}

extension Duration {
  private static let attosecondsPerNanosecond: Int64 = 1_000_000_000

  internal var nanoseconds: Int64 {
    let (seconds, attoseconds) = components
    return seconds * TimeUnits.nanosecondsPerSecond + attoseconds / Self.attosecondsPerNanosecond
  }
}
