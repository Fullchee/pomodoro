internal import Foundation

/// The one instant a daemon request or tick runs at, on both clocks, so its whole answer belongs to one Day.
///
/// The wall clock can step back past midnight at any time, so two readings of it can disagree about the Day.
internal struct Moment {
  internal let now: MonotonicInstant
  internal let wall: Date

  /// The Journal Day.
  internal var day: String { JournalDay.of(wall) }

  /// The wall-clock time of another monotonic instant, measured from this moment.
  internal func wall(at instant: MonotonicInstant) -> Date {
    let offset = Double((instant - now).nanoseconds) / Double(TimeUnits.nanosecondsPerSecond)
    return wall.addingTimeInterval(offset)
  }
}
