import Darwin
import Synchronization

/// A point on a clock that keeps counting through sleep and ignores wall-clock changes.
public struct MonotonicInstant: Codable, Comparable, Hashable, Sendable {
  public var nanoseconds: Int64

  public init(nanoseconds: Int64) {
    self.nanoseconds = nanoseconds
  }

  public static func < (lhs: Self, rhs: Self) -> Bool {
    lhs.nanoseconds < rhs.nanoseconds
  }

  public static func + (lhs: Self, rhs: Duration) -> Self {
    Self(nanoseconds: lhs.nanoseconds + rhs.nanoseconds)
  }

  public static func - (lhs: Self, rhs: Duration) -> Self {
    Self(nanoseconds: lhs.nanoseconds - rhs.nanoseconds)
  }

  public static func - (lhs: Self, rhs: Self) -> Duration {
    .nanoseconds(lhs.nanoseconds - rhs.nanoseconds)
  }
}

extension Duration {
  var nanoseconds: Int64 {
    let (seconds, attoseconds) = components
    return seconds * 1_000_000_000 + attoseconds / 1_000_000_000
  }
}

public protocol MonotonicClock: Sendable {
  var now: MonotonicInstant { get }
  /// Time spent asleep since boot. A rise between two reads means the Mac slept in between.
  var totalSleep: Duration { get }
}

/// `mach_continuous_time` keeps running while the Mac sleeps, so sleep counts as elapsed break time.
public struct MachContinuousClock: MonotonicClock {
  private let numer: Int64
  private let denom: Int64

  public init() {
    var info = mach_timebase_info_data_t()
    // mach_timebase_info only fills the struct passed in.
    unsafe mach_timebase_info(&info)
    numer = Int64(info.numer)
    denom = Int64(info.denom)
  }

  public var now: MonotonicInstant {
    MonotonicInstant(nanoseconds: Int64(mach_continuous_time()) * numer / denom)
  }

  /// `mach_absolute_time` stops in sleep and `mach_continuous_time` does not, so their gap is the sleep total.
  public var totalSleep: Duration {
    .nanoseconds((Int64(mach_continuous_time()) - Int64(mach_absolute_time())) * numer / denom)
  }
}

/// A clock tests move by hand to simulate time passing, sleep and wake.
public final class FakeClock: MonotonicClock {
  private let current: Mutex<(now: MonotonicInstant, slept: Duration)>

  public init(start: MonotonicInstant = MonotonicInstant(nanoseconds: 0)) {
    current = Mutex((start, .zero))
  }

  public var now: MonotonicInstant {
    current.withLock { $0.now }
  }

  public var totalSleep: Duration {
    current.withLock { $0.slept }
  }

  public func advance(by duration: Duration) {
    current.withLock { $0.now = $0.now + duration }
  }

  /// Time passes and counts as sleep, as when the lid is closed.
  public func sleep(for duration: Duration) {
    current.withLock {
      $0.now = $0.now + duration
      $0.slept += duration
    }
  }
}
