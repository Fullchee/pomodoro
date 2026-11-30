import Darwin
import Synchronization

/// A clock tests move by hand to simulate time passing, sleep and wake.
public final class FakeClock: MonotonicClock {
  private let current: Mutex<(now: MonotonicInstant, slept: Duration)>

  /// The current instant.
  public var now: MonotonicInstant {
    current.withLock { $0.now }
  }

  /// The total time counted as sleep.
  public var totalSleep: Duration {
    current.withLock { $0.slept }
  }

  /// Creates a clock at the given instant with no sleep counted.
  public init(start: MonotonicInstant = MonotonicInstant(nanoseconds: 0)) {
    current = Mutex((start, .zero))
  }

  /// Moves time forward without counting it as sleep.
  public func advance(by duration: Duration) {
    current.withLock { $0.now += duration }
  }

  /// Time passes and counts as sleep, as when the lid is closed.
  public func sleep(for duration: Duration) {
    current.withLock { clock in
      clock.now += duration
      clock.slept += duration
    }
  }

  deinit {
    // The mutex releases itself.
  }
}
