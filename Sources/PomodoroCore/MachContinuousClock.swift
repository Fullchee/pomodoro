import Darwin
import Synchronization

/// `mach_continuous_time` keeps running while the Mac sleeps, so sleep counts as elapsed break time.
public struct MachContinuousClock: MonotonicClock {
  private let numer: Int64
  private let denom: Int64

  /// The current instant, counting sleep.
  public var now: MonotonicInstant {
    MonotonicInstant(nanoseconds: Int64(mach_continuous_time()) * numer / denom)
  }

  /// `mach_absolute_time` stops in sleep and `mach_continuous_time` does not, so their gap is the sleep total.
  public var totalSleep: Duration {
    .nanoseconds((Int64(mach_continuous_time()) - Int64(mach_absolute_time())) * numer / denom)
  }

  /// Creates a clock using the Mac's timebase.
  public init() {
    var info = mach_timebase_info_data_t()
    // mach_timebase_info only fills the struct passed in.
    unsafe mach_timebase_info(&info)
    numer = Int64(info.numer)
    denom = Int64(info.denom)
  }
}
