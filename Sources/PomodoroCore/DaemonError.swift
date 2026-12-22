/// Why the daemon refused a request, or why it couldn't be reached.
public enum DaemonError: Error, Codable, Equatable, Sendable, CustomStringConvertible {
  case badRequest(String)
  case checkInNotDue
  case configLost
  case emptyIntention
  case emptyMeetingPattern
  case emptyPassword
  case invalidAlertURL(String)
  case invalidJournal(String)
  case invalidPlan(PlanError)
  case invalidScore(Int)
  case invalidSection(String)
  case invalidSetting(SettingsError)
  case noExtensionsLeft
  case notIdle
  case notLockApp
  case notOnBreak
  case notWorking
  case onBreak
  case outsideWorkHours(startHour: Int, endHour: Int)
  case passwordNotSet
  case reviewNotDue
  case unreachable(String)
  case wrongPassword

  /// A message saying what went wrong and what to do.
  public var description: String {
    switch self {
    case .notIdle:
      "A section or break is already running. "
        + "A plan can replace an auto-started section only in its first \(Rules.autoStartTakeoverMinutes) min."

    case .notWorking:
      "No section is running."

    case .invalidPlan(let error):
      "Plan rejected: \(error)"

    case .invalidSetting(let error):
      "Setting rejected: \(error)"

    case .passwordNotSet:
      "No settings password yet. The holder sets it with `pomo settings set-password`."

    case .wrongPassword:
      "Wrong settings password."

    case .emptyPassword:
      "The settings password can't be empty."

    case .onBreak:
      "Not during a break."

    case .noExtensionsLeft:
      "All \(Rules.extensionsPerDay) extensions are used today."

    case .outsideWorkHours(let start, let end):
      "Extensions work only Monday to Friday, \(start):00-\(end):00 Toronto time."

    case .notOnBreak:
      "No break is running."

    case .notLockApp:
      "Only the installed app at \(LockApp.executablePath) can attach as the lock."

    case .invalidAlertURL(let url):
      "Alert URLs must be https: \(url)"

    case .badRequest(let detail):
      "The daemon could not read the request: \(detail)"

    case .unreachable(let detail):
      "Can't reach pomodorod (is it installed?): \(detail)"

    case .invalidJournal(let detail):
      detail

    case .checkInNotDue:
      "No Check-in is due: it shows on the break lock at most once every few hours."

    case .emptyIntention:
      "An intention can't be empty."

    case .emptyMeetingPattern:
      "A Meeting pattern can't be empty. Pass no patterns to turn the Meeting hold off."

    case .reviewNotDue:
      "\"Did you do it?\" is answered once, on the break lock."

    case .invalidSection(let reason):
      "Section not saved: \(reason)"

    case .invalidScore(let score):
      "A Check-in score is 1-8, Storm to Sun: \(score)"

    case .configLost:
      "Settings are locked: the settings file is missing or unreadable after a password was set. "
        + "Only removing /Library/Application Support/Pomodoro by hand clears it, and the holder is alerted."
    }
  }

  internal init(_ refusal: TimelineError) {
    switch refusal {
    case .emptyIntention:
      self = .emptyIntention

    case .invalidPlan(let reason):
      self = .invalidPlan(reason)

    case .notIdle:
      self = .notIdle

    case .notOnBreak:
      self = .notOnBreak

    case .notWorking:
      self = .notWorking

    case .reviewNotDue:
      self = .reviewNotDue
    }
  }
}
