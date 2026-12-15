/// Messages the app and `pomo` send to `pomodorod`.
///
/// Only `extend` adds time to a section or ends a break, and only a few times a work day.
/// No request shortens a break.
public enum DaemonRequest: Codable, Equatable, Sendable {
  /// The app's poll: marks the connection as the lock app, so its drop during a break is tamper trigger 1.
  /// Carries idle time, the call reading and the Mac's Calendar, which only the login session can read.
  case attachApp(Activity)
  /// `just uninstall` asks this first.
  case authorizeUninstall(password: String)
  case changeSetting(name: String, value: Int, password: String)
  /// The lock screen's Storm to Sun picker, 1-8. Only while `checkInDue`.
  case checkIn(score: Int)
  /// `pomo context`.
  case context
  /// Deletes a section from today's Day timeline. Answers with `today`.
  case deleteSection(clientID: String)
  case done
  /// Adds `Rules.extensionMinutes` to the section, or ends the break with a run that long.
  case extend
  /// The break lock's extend button: adds `Rules.breakExtensionMinutes` to the break.
  case extendBreak
  case plan(Plan)
  case report(AppReport)
  /// The break lock's "Did you do it?" about the section the break follows.
  case review(SectionReview)
  /// Adds a section to today's Day timeline, or changes one from any device. Answers with `today`.
  case saveSection(DaySection)
  case setAlerts(AlertConfig, password: String)
  /// Labels the next section from the break lock or while idle, or renames the running one.
  ///
  /// Ends a break whose time is up.
  case setIntention(String)
  /// The Journal URL and the Access service token; nil turns sync off.
  case setJournal(JournalConfig?, password: String)
  /// Replaces the Meeting patterns; an empty list turns the Meeting hold off.
  case setMeetingPatterns([String], password: String)
  /// Set once by the holder; changing it later needs the current password.
  case setPassword(current: String?, new: String)
  case settings
  case skipCheckIn
  /// The Stand-up note's plain text, sent when a lock lifts; the daemon queues it for the Journal if it changed.
  case standupNote(String)
  case start(minutes: Int, label: String)
  case status
  /// Today's sections for the Break lock's Day timeline.
  case today

  /// Requests the settings password guards, or would set it.
  internal var changesSettings: Bool {
    switch self {
    case .changeSetting, .setPassword, .setAlerts, .authorizeUninstall, .setJournal, .setMeetingPatterns:
      true

    default:
      false
    }
  }
}
