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
  /// Minutes one extension adds; fixed.
  public static let extensionMinutes = 30
  /// Extensions allowed per Journal Day; fixed, so no setting turns the limit off.
  public static let extensionsPerDay = 3
  /// Monday to Friday, as Gregorian weekdays (Sunday is 1).
  private static let workWeekdays = 2...6

  /// Minutes of the break after a short section.
  public var shortBreakMinutes = 5
  /// Minutes of the break after a long section.
  public var longBreakMinutes = 10
  /// Sections up to this length get the short break.
  public var shortBreakMaxSectionMinutes = 30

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
  /// Minutes each tamper event adds to the next break.
  public var tamperPenaltyMinutes = 5
  /// The most tamper minutes one break can carry.
  public var tamperPenaltyCapMinutes = 30
  /// Minutes a section must end before a calendar event.
  public var calendarGapMinutes = 5
  /// The hour the work day starts, Monday to Friday in Toronto; extensions work only in the work day.
  public var workDayStartHour = 9
  /// The hour the work day ends, exclusive.
  public var workDayEndHour = 17

  /// Creates the default settings.
  public init() {
    // Every setting has its default.
  }

  /// Decodes settings, including ones saved before the work day existed.
  ///
  /// An older config.json still loads, so an upgrade keeps every setting.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    shortBreakMinutes = try container.decode(Int.self, forKey: .shortBreakMinutes)
    longBreakMinutes = try container.decode(Int.self, forKey: .longBreakMinutes)
    shortBreakMaxSectionMinutes = try container.decode(Int.self, forKey: .shortBreakMaxSectionMinutes)
    warningMinutes = try container.decode(Int.self, forKey: .warningMinutes)
    strongWarningMinutes = try container.decode(Int.self, forKey: .strongWarningMinutes)
    countdownSeconds = try container.decode(Int.self, forKey: .countdownSeconds)
    callDelayCapMinutes = try container.decode(Int.self, forKey: .callDelayCapMinutes)
    checkInIntervalHours = try container.decode(Int.self, forKey: .checkInIntervalHours)
    stormOrRainCapMinutes = try container.decode(Int.self, forKey: .stormOrRainCapMinutes)
    tamperPenaltyMinutes = try container.decode(Int.self, forKey: .tamperPenaltyMinutes)
    tamperPenaltyCapMinutes = try container.decode(Int.self, forKey: .tamperPenaltyCapMinutes)
    calendarGapMinutes = try container.decode(Int.self, forKey: .calendarGapMinutes)
    workDayStartHour = try container.decodeIfPresent(Int.self, forKey: .workDayStartHour) ?? workDayStartHour
    workDayEndHour = try container.decodeIfPresent(Int.self, forKey: .workDayEndHour) ?? workDayEndHour
  }

  /// Monday to Friday, from `workDayStartHour` up to `workDayEndHour`, in the Journal's Toronto time.
  public func isWorkDay(at date: Date) -> Bool {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = JournalDay.timeZone
    let parts = calendar.dateComponents([.weekday, .hour], from: date)
    guard let weekday = parts.weekday, let hour = parts.hour else {
      preconditionFailure("a Gregorian date always has a weekday and an hour")
    }
    return Self.workWeekdays.contains(weekday) && (workDayStartHour..<workDayEndHour).contains(hour)
  }

  /// The break after a section of the given length: short up to `shortBreakMaxSectionMinutes`, else long.
  public func breakLength(afterSectionMinutes minutes: Int) -> Duration {
    .minutes(minutes <= shortBreakMaxSectionMinutes ? shortBreakMinutes : longBreakMinutes)
  }

  /// Storm or Rain lowers the fixed cap to the Storm or Rain setting; it never raises it.
  public func maxSectionMinutes(zone: CheckInZone?) -> Int {
    guard let zone, zone.capsSections else {
      return Self.sectionMinutes.upperBound
    }
    return min(stormOrRainCapMinutes, Self.sectionMinutes.upperBound)
  }

  /// The warning level for the time left in a section.
  public func warningLevel(remaining: Duration) -> WarningLevel {
    if remaining <= .seconds(countdownSeconds) {
      return .countdown
    }
    if remaining <= .minutes(strongWarningMinutes) {
      return .urgent
    }
    if remaining <= .minutes(warningMinutes) {
      return .notice
    }
    return .quiet
  }
}
