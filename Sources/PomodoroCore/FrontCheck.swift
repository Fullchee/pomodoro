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

  /// `lock` is the lock that shows, or nil for none; `sessionLocked` is whether the macOS lock screen is up.
  public init(_ event: FrontEvent, lock: LockScreen?, sessionLocked: Bool) {
    guard let lock else {
      self.init(escape: nil, takesFrontBack: false)
      return
    }
    let check = Self.whileLocked(event, sessionLocked: sessionLocked)
    // Only a Break is enforced; the Start lock, which has no break time, is not.
    let isEnforced = lock.breakLeft != nil
    self.init(escape: isEnforced ? check.escape : nil, takesFrontBack: check.takesFrontBack)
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
