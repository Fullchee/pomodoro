/// Something that may have moved the front away from the lock, or lets the lock have it again.
public enum FrontEvent: Equatable, Sendable {
  /// An app came to the front, Pomodoro included.
  case appActivated(bundleID: String?, isPomodoro: Bool)
  /// A tick found Pomodoro without the front, which no notification may have reported.
  case inactiveAtTick(frontmost: String?)
  /// macOS told Pomodoro that it lost the front.
  case resignedActive(frontmost: String?)
  /// The macOS lock screen went away.
  case screenUnlocked
  /// The user session left the screen, for another user or the login window.
  case sessionResigned
}
