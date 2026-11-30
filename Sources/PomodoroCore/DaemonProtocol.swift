/// Messages the app and `pomo` send to `pomodorod`. No request adds time to a section or ends a break.
public enum DaemonRequest: Codable, Equatable, Sendable {
  case status
  case start(minutes: Int, label: String?)
  case plan(Plan)
  case done
  /// The app's poll: marks the connection as the lock app, so its drop during a break is tamper trigger 1.
  /// Carries idle time and the call reading, which only the login session can read.
  case attachApp(Activity)
  case report(AppReport)
  case settings
  case changeSetting(name: String, value: Int, password: String)
  /// Set once by the holder; changing it later needs the current password.
  case setPassword(current: String?, new: String)
  case setAlerts(AlertConfig, password: String)
  /// `just uninstall` asks this first.
  case authorizeUninstall(password: String)
  /// The Journal URL and the Access service token; nil turns sync off.
  case setJournal(JournalConfig?, password: String)
  /// The lock screen's Storm to Sun picker, 1-8. Only while `checkInDue`.
  case checkIn(score: Int)
  case skipCheckIn
  /// `pomo context`.
  case context
}

/// Tampering only the app can see.
public enum AppReport: Codable, Equatable, Sendable {
  case lockEscaped(reason: String)
  case selfTestFailed([String])
}

public enum DaemonResponse: Codable, Equatable, Sendable {
  case status(Status)
  case settings(Rules)
  case context(PlanContext)
  case ok
  case failure(DaemonError)
}

public enum DaemonError: Error, Codable, Equatable, Sendable, CustomStringConvertible {
  case notIdle
  case notWorking
  case invalidPlan(PlanError)
  case invalidSetting(SettingsError)
  case passwordNotSet
  case wrongPassword
  case emptyPassword
  case onBreak
  case notLockApp
  case invalidAlertURL(String)
  case badRequest(String)
  case unreachable(String)
  case invalidJournal(String)
  case checkInNotDue
  case invalidScore(Int)
  case configLost

  public var description: String {
    switch self {
    case .notIdle:
      "A section or break is already running. A plan can replace an auto-started section only in its first \(Rules.autoStartTakeoverMinutes) min."
    case .notWorking: "No section is running."
    case .invalidPlan(let error): "Plan rejected: \(error)"
    case .invalidSetting(let error): "Setting rejected: \(error)"
    case .passwordNotSet: "No settings password yet. The holder sets it with `pomo settings set-password`."
    case .wrongPassword: "Wrong settings password."
    case .emptyPassword: "The settings password can't be empty."
    case .onBreak: "Not during a break. Nothing ends a break early."
    case .notLockApp: "Only the installed app at \(LockApp.executablePath) can attach as the lock."
    case .invalidAlertURL(let url): "Alert URLs must be https: \(url)"
    case .badRequest(let detail): "The daemon could not read the request: \(detail)"
    case .unreachable(let detail): "Can't reach pomodorod (is it installed?): \(detail)"
    case .invalidJournal(let detail): detail
    case .checkInNotDue: "No Check-in is due: it shows on the break lock at most once every few hours."
    case .invalidScore(let score): "A Check-in score is 1-8, Storm to Sun: \(score)"
    case .configLost:
      "Settings are locked: the settings file is missing or unreadable after a password was set. Only removing /Library/Application Support/Pomodoro by hand clears it, and the holder is alerted."
    }
  }
}

/// What `pomo status` prints and the app renders.
public struct Status: Codable, Equatable, Sendable {
  public var phase: Phase
  /// Time left in the section or break; nil when idle.
  public var remainingSeconds: Int?
  /// The section running, or the one the break follows; nil when idle.
  public var section: SectionStatus?
  public var rules: Rules
  /// Tamper minutes the next break will add.
  public var penaltyMinutes: Int
  /// `start` and `plan` would be accepted now: idle, or an auto-started section in its takeover window.
  public var canStartPlan: Bool
  /// The break lock shows the Storm to Sun picker.
  public var checkInDue = false

  public init(_ timeline: Timeline, at now: MonotonicInstant) {
    phase = timeline.phase(at: now)
    rules = timeline.rules
    remainingSeconds = timeline.remaining(at: now).map(Display.wholeSeconds)
    penaltyMinutes = timeline.penaltyMinutes
    canStartPlan = timeline.canStartPlan(at: now)
    switch timeline.state {
    case .idle:
      section = nil
    case .working(let active), .callHold(let active):
      let length = timeline.breakLength(afterSectionMinutes: active.section.minutes)
      section = SectionStatus(
        active.plan, index: active.index, outcome: nil, breakLength: length, autoStarted: active.autoStarted)
    case .onBreak(let rest):
      section = SectionStatus(
        rest.plan, index: rest.index, outcome: rest.outcome, breakLength: rest.endsAt - rest.startedAt,
        autoStarted: false)
    }
  }

  /// Time left once `elapsed` has passed since this status was read. The app counts down with it between polls,
  /// so a daemon restart mid-break doesn't lift the lock early.
  public func remaining(after elapsed: Duration) -> Duration? {
    remainingSeconds.map { max(.seconds($0) - elapsed, .zero) }
  }
}

public struct SectionStatus: Codable, Equatable, Sendable {
  public var task: String
  public var label: String
  /// 1-based position in the plan.
  public var number: Int
  public var count: Int
  public var minutes: Int
  /// Only during a break: how the section ended.
  public var outcome: SectionOutcome?
  /// The break after this section, with any tamper penalty.
  public var breakMinutes: Int
  public var autoStarted: Bool

  init(_ plan: Plan, index: Int, outcome: SectionOutcome?, breakLength: Duration, autoStarted: Bool) {
    task = plan.task
    label = plan.sections[index].label
    number = index + 1
    count = plan.sections.count
    minutes = plan.sections[index].minutes
    self.outcome = outcome
    breakMinutes = Display.wholeSeconds(breakLength) / 60
    self.autoStarted = autoStarted
  }
}

/// Everything the daemon logs.
public enum DaemonLogEntry: Equatable, Sendable {
  case timeline(TimelineEvent)
  case tamper(Tamper)
  /// A section ran out during a call; the reading shows which apps held the mic.
  case callHeld(CallReading)
  case settingChanged(name: String, value: Int)
  case passwordSet
  case alertsSet
  case journalSet
  /// A Journal call that was refused for good (400) or answered 409; the data stays on the Mac.
  case journalRefused(String)
  case deliveryFailed(String)
  case uninstallAuthorized
  case storeFailed(String)
}
