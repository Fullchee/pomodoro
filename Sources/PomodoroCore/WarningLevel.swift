/// The pre-lock warning gets stronger as the section runs out.
public enum WarningLevel: Int, Comparable, Sendable {
  /// Countdown seconds left (10 by default).
  case countdown = 3
  /// Warning minutes left (5 by default).
  case notice = 1
  /// No warning yet.
  case quiet = 0
  /// Strong-warning minutes left (1 by default).
  case urgent = 2

  /// Whether the panel offers to start the Break now; the countdown is too short to aim a click.
  public var offersStoppingPoint: Bool {
    self == .notice || self == .urgent
  }

  /// Orders levels from quiet to countdown.
  public static func < (lhs: Self, rhs: Self) -> Bool {
    lhs.rawValue < rhs.rawValue
  }
}
