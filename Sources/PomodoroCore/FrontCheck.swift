/// Decides what a front event means for the lock: whether it is an escape, and whether to take the front back.
///
/// Give it every event, whether or not a lock shows.
public struct FrontCheck: Equatable, Sendable {
  /// The process that draws the macOS lock screen, the login window and the logout and Force Quit dialogs.
  private static let loginWindowBundleID = "com.apple.loginwindow"

  /// The reason to report as tamper trigger 6, or nil when nobody escaped.
  public let escape: String?
  /// Whether the lock must come to the front again.
  public let takesFrontBack: Bool

  /// `enforcesBreak` is whether a Break holds the user at this moment.
  ///
  /// The lock can still show for one tick after its Break ends, and leaving it then is no escape.
  public init(_ event: FrontEvent, lockShows: Bool, enforcesBreak: Bool, sessionLocked: Bool) {
    guard lockShows else {
      self.init(escape: nil, takesFrontBack: false)
      return
    }
    let check = Self.whileLocked(event, sessionLocked: sessionLocked)
    self.init(escape: enforcesBreak ? check.escape : nil, takesFrontBack: check.takesFrontBack)
  }

  private init(escape: String?, takesFrontBack: Bool) {
    self.escape = escape
    self.takesFrontBack = takesFrontBack
  }

  private static func whileLocked(_ event: FrontEvent, sessionLocked: Bool) -> Self {
    switch event {
    case .appActivated(_, isPomodoro: true):
      Self(escape: nil, takesFrontBack: false)

    case .appActivated(let bundleID, isPomodoro: false):
      frontLost("app activated: \(bundleID ?? "unknown app")", to: bundleID, sessionLocked: sessionLocked)

    case .resignedActive(let frontmost):
      frontLost("app resigned active", to: frontmost, sessionLocked: sessionLocked)

    case .inactiveAtTick(let frontmost):
      frontLost("app inactive at tick", to: frontmost, sessionLocked: sessionLocked)

    case .sessionResigned:
      Self(escape: "session resigned: user switch or login window", takesFrontBack: false)

    case .screenUnlocked:
      Self(escape: nil, takesFrontBack: true)
    }
  }

  /// Screen lock counts as break time, so the macOS lock screen keeps the front until the screen unlocks.
  ///
  /// A login window dialog on an unlocked screen is no escape, but it would leave the lock without kiosk options.
  private static func frontLost(_ reason: String, to frontmost: String?, sessionLocked: Bool) -> Self {
    let isEscape = !sessionLocked && frontmost != loginWindowBundleID
    return Self(escape: isEscape ? reason : nil, takesFrontBack: !sessionLocked)
  }
}
