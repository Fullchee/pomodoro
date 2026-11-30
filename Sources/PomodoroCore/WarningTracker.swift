/// Fires each warning level once per section, even when sleep skips past a level.
public struct WarningTracker: Equatable, Sendable {
  /// The strongest level shown so far this section.
  public private(set) var fired: WarningLevel = .quiet

  /// Creates a tracker with nothing shown yet.
  public init() {
    // A tracker starts with nothing shown.
  }

  /// Returns the level to show now, or nil when it was already shown.
  public mutating func update(remaining: Duration, rules: Rules) -> WarningLevel? {
    let level = rules.warningLevel(remaining: remaining)
    guard level > fired else {
      return nil
    }
    fired = level
    return level
  }

  /// Clears the shown level for a new section.
  public mutating func reset() {
    fired = .quiet
  }
}
