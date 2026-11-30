/// Messages the app and `pomo` send to `pomodorod`. No request adds time to a section or ends a break.
public enum DaemonRequest: Codable, Equatable, Sendable {
  case status
  case start(minutes: Int, label: String?)
  case plan(Plan)
  case done
  /// The app's poll: marks the connection as the lock app, so its drop during a break is tamper trigger 1.
  case attachApp
  case report(AppReport)
  case settings
  case changeSetting(name: String, value: Int, password: String)
  /// Set once by the holder; changing it later needs the current password.
  case setPassword(current: String?, new: String)
  /// `make uninstall` asks this first.
  case authorizeUninstall(password: String)
}

/// Tampering only the app can see.
public enum AppReport: Codable, Equatable, Sendable {
  case lockEscaped(reason: String)
  case selfTestFailed([String])
}

public enum DaemonResponse: Codable, Equatable, Sendable {
  case status(Status)
  case settings(Rules)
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
  case badRequest(String)
  case unreachable(String)

  public var description: String {
    switch self {
    case .notIdle: "A section or break is already running. Plan the rest after the break."
    case .notWorking: "No section is running."
    case .invalidPlan(let error): "Plan rejected: \(error)"
    case .invalidSetting(let error): "Setting rejected: \(error)"
    case .passwordNotSet: "No settings password yet. The holder sets it with `pomo settings set-password`."
    case .wrongPassword: "Wrong settings password."
    case .emptyPassword: "The settings password can't be empty."
    case .onBreak: "Not during a break. Nothing ends a break early."
    case .notLockApp: "Only the installed app at \(LockApp.executablePath) can attach as the lock."
    case .badRequest(let detail): "The daemon could not read the request: \(detail)"
    case .unreachable(let detail): "Can't reach pomodorod (is it installed?): \(detail)"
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

  public init(_ timeline: Timeline, at now: MonotonicInstant) {
    phase = timeline.phase(at: now)
    rules = timeline.rules
    remainingSeconds = timeline.remaining(at: now).map(Display.wholeSeconds)
    switch timeline.state {
    case .idle:
      section = nil
    case .working(let active):
      let length = rules.breakLength(afterSectionMinutes: active.section.minutes)
      section = SectionStatus(active.plan, index: active.index, outcome: nil, breakLength: length)
    case .onBreak(let rest):
      section = SectionStatus(rest.plan, index: rest.index, outcome: rest.outcome, breakLength: rest.endsAt - rest.startedAt)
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
  /// The break after this section.
  public var breakMinutes: Int

  init(_ plan: Plan, index: Int, outcome: SectionOutcome?, breakLength: Duration) {
    task = plan.task
    label = plan.sections[index].label
    number = index + 1
    count = plan.sections.count
    minutes = plan.sections[index].minutes
    self.outcome = outcome
    breakMinutes = Display.wholeSeconds(breakLength) / 60
  }
}

/// Tamper triggers M2 detects. M4 adds the log file, the penalty and alerts.
public enum Tamper: Codable, Equatable, Sendable {
  case appGoneDuringBreak
  case restartDuringBreak
  case lockEscaped(reason: String)
  case selfTestFailed([String])
  case wrongPassword(times: Int)

  /// The trigger number in the spec's tamper table.
  public var trigger: Int {
    switch self {
    case .appGoneDuringBreak: 1
    case .restartDuringBreak: 5
    case .lockEscaped: 6
    case .selfTestFailed: 7
    case .wrongPassword: 8
    }
  }
}

/// Everything the daemon logs.
public enum DaemonLogEntry: Equatable, Sendable {
  case timeline(TimelineEvent)
  case tamper(Tamper)
  case settingChanged(name: String, value: Int)
  case passwordSet
  case uninstallAuthorized
  case storeFailed(String)
}
