public import Foundation

/// Every rule from the spec's rules table.
///
/// `static` constants are fixed: no setting or password changes them.
/// Instance properties are settings behind the settings password; see `Settings.swift`.
public struct Rules: Codable, Equatable, Sendable {
  /// The allowed section lengths in minutes; fixed.
  ///
  /// The 45-minute cap is the point of the app, so nothing may raise it.
  public static let sectionMinutes: ClosedRange<Int> = 10...45
  /// The default section length in minutes; fixed.
  ///
  /// Manual, auto-started and offline sections run this long.
  public static let defaultSectionMinutes = 25
  /// How long a plan may replace an auto-started section, in minutes; fixed.
  ///
  /// Auto-start fires within a second of input, so `pomo plan` may replace an auto-started section this early.
  /// It stays below the shortest section, so a takeover never ends a section in the past.
  public static let autoStartTakeoverMinutes = 5
  /// Minutes of the shortest break, after a Work session of `defaultSectionMinutes` or less; fixed.
  public static let breakMinutes = 5
  /// Minutes of the break after a Work session up to the 45-minute cap; fixed.
  public static let mediumBreakMinutes = 10
  /// Minutes of the break after an extended Work session, or one held past the 45-minute cap; fixed.
  public static let longBreakMinutes = 15
  /// The most `stormOrRainExtraBreakMinutes` may be; fixed, so the longest Break fits the Journal's limit.
  public static let maxExtraBreakMinutes = JournalCall.breakMinutes.upperBound - longBreakMinutes
  /// Minutes one extension adds; fixed.
  public static let extensionMinutes = 30
  /// Extensions allowed per Journal Day; fixed, so no setting turns the limit off.
  public static let extensionsPerDay = 3
  /// Monday to Friday, as Gregorian weekdays (Sunday is 1).
  private static let workWeekdays = 2...6
  /// `breakMinutes` as a duration.
  public static let breakLength: Duration = .minutes(breakMinutes)
  /// Minutes the break lock's extend button adds; fixed.
  public static let breakExtensionMinutes = 5
  /// Minutes the break lock shows the review before its rest phase starts by itself; fixed.
  public static let breakReviewMinutes = 2
  /// Minutes left in the Break when its lock asks for the Intention; fixed.
  public static let breakIntentionMinutes = 1
  /// The longest a Held meeting can hold off the break, in minutes; fixed, and one Meeting hold per Toronto Day.
  ///
  /// A setting could raise it, and a meeting that skips the break is the impulse the app exists to stop.
  public static let meetingHoldCapMinutes = 60
  /// Only events in a Mac Calendar account whose name ends in this count as busy: work meetings, not personal plans.
  public static let busyAccountDomain = "@citylitics.com"

  /// Minutes left when the first warning shows.
  public var warningMinutes = 5
  /// Minutes left when the strong warning shows.
  public var strongWarningMinutes = 1
  /// Seconds left when the countdown shows.
  public var countdownSeconds = 10

  /// The longest a call can hold off the break, in minutes.
  public var callDelayCapMinutes = 30
  /// Hours between Check-ins on the break lock.
  public var checkInIntervalHours = 2
  /// The longest section allowed on a Storm or Rain Day, in minutes.
  public var stormOrRainCapMinutes = 25
  /// Minutes added to every Break on a Storm or Rain Day.
  public var stormOrRainExtraBreakMinutes = 5
  /// Minutes a section's break must end before a calendar event.
  public var calendarGapMinutes = 5

  /// The hour the work day starts, Monday to Friday in Toronto; extensions work only in the work day.
  public var workDayStartHour = 9
  /// The hour the work day ends, exclusive.
  public var workDayEndHour = 17

  /// Creates the default settings.
  public init() {
    // Every setting has its default.
  }

  /// Longer breaks help more after demanding work (Albulescu et al. 2022); the bands are a first guess.
  public static func breakMinutes(afterWorkMinutes work: Int, extended: Bool) -> Int {
    if extended || work > sectionMinutes.upperBound {
      return longBreakMinutes
    }
    return work > defaultSectionMinutes ? mediumBreakMinutes : breakMinutes
  }

  /// Monday to Friday, from `workDayStartHour` up to `workDayEndHour`, in the Journal's Toronto time.
  public func isWorkHours(at date: Date) -> Bool {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = JournalDay.timeZone
    let parts = calendar.dateComponents([.weekday, .hour], from: date)
    guard let weekday = parts.weekday, let hour = parts.hour else {
      preconditionFailure("a Gregorian date always has a weekday and an hour")
    }
    return Self.workWeekdays.contains(weekday) && (workDayStartHour..<workDayEndHour).contains(hour)
  }

  /// Minutes a section must end before a calendar event, so its shortest break for `zone` also ends before it.
  internal func minutesBeforeEvent(zone: CheckInZone?) -> Int {
    calendarGapMinutes + Self.breakMinutes + extraBreakMinutes(zone: zone)
  }

  /// Low-energy Days need more rest as well as less load; see item 6 of the breaks research note.
  internal func extraBreakMinutes(zone: CheckInZone?) -> Int {
    zone?.isStormOrRain == true ? stormOrRainExtraBreakMinutes : 0
  }

  /// Storm or Rain lowers the fixed cap to the Storm or Rain setting; it never raises it.
  public func maxSectionMinutes(zone: CheckInZone?) -> Int {
    guard let zone, zone.isStormOrRain else {
      return Self.sectionMinutes.upperBound
    }
    return min(stormOrRainCapMinutes, Self.sectionMinutes.upperBound)
  }
}
