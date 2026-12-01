import CoreGraphics

/// The macOS lock screen covers the break lock, so losing the front to it is no escape.
///
/// Screen lock and sleep count as break time; see `docs/research/macos-break-blocker.md`.
public enum ScreenLock {
  /// The process that draws the lock screen and the login window.
  public static let loginWindowBundleID = "com.apple.loginwindow"

  /// Whether the lock screen, not the user, took the front from the break lock.
  ///
  /// `frontmost` is the app that took the front; `sessionLocked` comes from `sessionIsLocked()`.
  public static func tookFront(frontmost: String?, sessionLocked: Bool) -> Bool {
    sessionLocked || frontmost == loginWindowBundleID
  }

  /// No session dictionary, or no lock key in it, means the screen is unlocked.
  public static func sessionIsLocked() -> Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
  }
}
