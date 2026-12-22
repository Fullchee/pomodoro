/// The warning before a Break gets stronger as the Work session runs out.
public enum WarningLevel: Int, Comparable, Sendable {
  /// Countdown seconds left (10 by default).
  case countdown = 3
  /// Warning minutes left (5 by default).
  case notice = 1
  /// Strong-warning minutes left (1 by default).
  case urgent = 2

  /// Orders levels from notice to countdown.
  public static func < (lhs: Self, rhs: Self) -> Bool {
    lhs.rawValue < rhs.rawValue
  }
}
