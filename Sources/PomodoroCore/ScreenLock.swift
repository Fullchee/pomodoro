import CoreGraphics

/// The macOS lock screen, which covers the Break lock.
public enum ScreenLock {
  /// No session dictionary, or no lock key in it, means the screen is unlocked.
  public static func sessionIsLocked() -> Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
  }
}
