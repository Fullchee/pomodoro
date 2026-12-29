/// Text the menu bar and lock screen show.
///
/// Kept here so it stays testable without AppKit.
public enum Display {
  /// The question above the Check-in buttons.
  public static let checkInPrompt = "How are you? Storm to Sun"

  /// One button per score, each named for its zone: "1 Storm" to "8 Sun".
  public static let checkInChoices: [(score: Int, title: String)] = CheckInZone.scores.map { score in
    guard let zone = CheckInZone(score: score) else {
      preconditionFailure("CheckInZone.scores holds only scores that map to a zone")
    }
    return (score, "\(score) \(zone.title)")
  }

  /// The break lock's extend button.
  public static let extendBreakTitle = "+\(Rules.breakExtensionMinutes) min break"
  /// The body signals to check for in the rest phase; it asks for no answer.
  public static let bodyCheck = "Water? Food? Toilet? Move?"
  /// The most items the break lock lists from one service, such as Jira.
  public static let maxPicks = 10
  /// The question above the intention field on the break lock.
  public static let intentionPrompt = "What's your intention for the next session?"

  /// Seconds below this get a leading zero in `m:ss`.
  private static let smallestTwoDigitSeconds = 10

  /// `m:ss`, rounding up so the countdown reads 0:00 only when time is up.
  public static func clock(_ duration: Duration) -> String {
    let seconds = wholeSeconds(duration)
    let minutes = seconds / TimeUnits.secondsPerMinute
    let rest = seconds % TimeUnits.secondsPerMinute
    return "\(minutes):\(rest < smallestTwoDigitSeconds ? "0" : "")\(rest)"
  }

  /// Whole minutes as `25m`, rounding up so it reads 0m only when time is up.
  public static func minutes(_ duration: Duration) -> String {
    let perMinute = TimeUnits.secondsPerMinute
    return "\((wholeSeconds(duration) + perMinute - 1) / perMinute)m"
  }

  /// Whole minutes in the rounded-up seconds.
  public static func wholeMinutes(_ duration: Duration) -> Int {
    wholeSeconds(duration) / TimeUnits.secondsPerMinute
  }

  /// Seconds left, rounded up and never negative.
  public static func wholeSeconds(_ duration: Duration) -> Int {
    let perSecond = TimeUnits.nanosecondsPerSecond
    return Int((max(duration.nanoseconds, 0) + perSecond - 1) / perSecond)
  }

  /// Why auto-start can't see today's events, or nil when it can.
  public static func calendarLine(_ source: BusyTimes.Source) -> String? {
    switch source {
    case .ok:
      nil

    case .notAllowed:
      "Calendar: not allowed. Pomodoro is off in Privacy & Security > Calendars"

    case .unknown:
      "Calendar: not read yet"
    }
  }

  /// The Break lock's heading: how long the break is, the work that earned it, and the Check-in that lengthened it.
  public static func breakHeading(breakMinutes: Int, workMinutes: Int, lengthenedBy zone: CheckInZone?) -> String {
    let checkIn = zone.map { " and a \($0.title) Check-in" } ?? ""
    return "Break: \(breakMinutes) min, after \(workMinutes) min of work\(checkIn)"
  }

  /// The question above the review buttons, about the section the break follows.
  public static func reviewPrompt(label: String) -> String {
    "Did you do it? \(label)"
  }
}
