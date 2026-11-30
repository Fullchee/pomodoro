/// The pre-lock warning gets stronger as the section runs out.
public enum WarningLevel: Int, Comparable, Sendable {
  case none
  /// Warning minutes left (5 by default).
  case notice
  /// Strong-warning minutes left (1 by default).
  case urgent
  /// Countdown seconds left (10 by default).
  case countdown

  public static func < (lhs: Self, rhs: Self) -> Bool {
    lhs.rawValue < rhs.rawValue
  }
}

extension Rules {
  public func warningLevel(remaining: Duration) -> WarningLevel {
    if remaining <= .seconds(countdownSeconds) { return .countdown }
    if remaining <= .seconds(60 * strongWarningMinutes) { return .urgent }
    if remaining <= .seconds(60 * warningMinutes) { return .notice }
    return .none
  }
}

/// Fires each warning level once per section, even when sleep skips past a level.
public struct WarningTracker: Equatable, Sendable {
  public private(set) var fired: WarningLevel = .none

  public init() {}

  /// Returns the level to show now, or nil when it was already shown.
  public mutating func update(remaining: Duration, rules: Rules) -> WarningLevel? {
    let level = rules.warningLevel(remaining: remaining)
    guard level > fired else { return nil }
    fired = level
    return level
  }

  public mutating func reset() {
    fired = .none
  }
}
