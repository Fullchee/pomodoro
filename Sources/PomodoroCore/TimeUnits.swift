/// Fixed unit conversions; nothing here depends on the calendar.
internal enum TimeUnits {
  internal static let secondsPerMinute = 60
  internal static let minutesPerHour = 60
  internal static let hoursPerDay = 24
  internal static let nanosecondsPerSecond: Int64 = 1_000_000_000
}

extension Duration {
  /// A whole number of minutes.
  internal static func minutes(_ count: Int) -> Self {
    .seconds(count * TimeUnits.secondsPerMinute)
  }
}
