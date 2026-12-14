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
  /// The most items the break lock lists from one service, such as Jira.
  public static let maxPicks = 10
  /// The question above the intention field on the break lock.
  public static let intentionPrompt = "What's your intention for the next session?"
  /// The lock before an auto-start, which waits for an intention.
  public static let startLockLines = ["Ready to work", "Set your intention to start a session"]

  /// Seconds below this get a leading zero in `m:ss`.
  private static let smallestTwoDigitSeconds = 10

  /// The extend button on the menu and the break lock, with how many are left today.
  public static func extendTitle(left: Int) -> String {
    "Add \(Rules.extensionMinutes) min (\(left) left today)"
  }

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

  /// The menu bar title for a phase and the time left; minutes only, so it changes once a minute.
  ///
  /// Idle shows only the glyph.
  public static func menuTitle(phase: Phase, remaining: Duration?) -> String {
    guard let remaining else {
      return ""
    }
    switch phase {
    case .onBreak:
      return "Break \(minutes(remaining))"

    case .callHold:
      return "Call \(minutes(remaining))"

    case .meetingHold:
      return "Meeting \(minutes(remaining))"

    case .idle, .working, .warning:
      return minutes(remaining)
    }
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

    case .notSetUp:
      "Calendar: not set up. Run pomo settings set-journal"

    case .notConnected:
      "Calendar: not connected. Link Google Calendar in the Journal"

    case .unreachable:
      "Calendar: unreachable. The Journal or Google Calendar failed to answer"

    case .notAllowed:
      "Calendar: not allowed. Turn on Pomodoro in Privacy & Security > Calendars"

    case .unknown:
      "Calendar: not read yet"
    }
  }

  /// The question above the review buttons, about the section the break follows.
  public static func reviewPrompt(label: String) -> String {
    "Did you do it? \(label)"
  }

  /// The lines the break lock shows: "Break", the minutes left, the label and, once time is up, the intention ask.
  public static func lockLines(label: String, remaining: Duration, holdsForIntention: Bool) -> [String] {
    let lines = ["Break", minutes(remaining), label]
    return holdsForIntention ? lines + ["Set your intention to end the break"] : lines
  }

  /// The corner badge's text: the running session's label, or nil when no session runs.
  public static func badgeText(phase: Phase, label: String?) -> String? {
    switch phase {
    case .working, .warning, .callHold, .meetingHold:
      label

    case .idle, .onBreak:
      nil
    }
  }

  /// The warning panel's text for a level, or nil when quiet.
  public static func warningText(_ level: WarningLevel, remaining: Duration) -> String? {
    switch level {
    case .quiet:
      nil

    case .notice:
      "Break in \(minutes(remaining)). Wrap up."

    case .urgent:
      "Break in \(minutes(remaining)). Save your work now."

    case .countdown:
      "Locking in \(clock(remaining))"
    }
  }
}
