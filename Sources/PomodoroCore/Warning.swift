/// Decides the banner before a Break from what the app shows: its level, its text and when to play a sound.
///
/// Give it the content on every render, a lock included: anything but a warning makes the next warning start over.
public struct Warning: Sendable {
  /// The strongest level shown so far in this warning; a level never drops, even when a poll adds time back.
  private var shown: WarningLevel?

  /// Creates a warning with nothing shown yet.
  public init() {
    // Nothing is shown until the first warning.
  }

  private static func level(remaining: Duration, rules: Rules) -> WarningLevel? {
    if remaining <= .seconds(rules.countdownSeconds) {
      return .countdown
    }
    if remaining <= .minutes(rules.strongWarningMinutes) {
      return .urgent
    }
    if remaining <= .minutes(rules.warningMinutes) {
      return .notice
    }
    return nil
  }

  private static func text(_ level: WarningLevel, remaining: Duration) -> String {
    switch level {
    case .notice:
      "Your planned break starts in \(Display.minutes(remaining))."

    case .urgent:
      "Your planned break starts in \(Display.minutes(remaining)).\nA good moment to save your work."

    case .countdown:
      "Locking in \(Display.clock(remaining))"
    }
  }

  /// The banner to show now, or nil for none.
  public mutating func banner(for content: AppScreen.Content) -> WarningBanner? {
    guard case .warning(let remaining, let rules) = content else {
      shown = nil
      return nil
    }
    let previous = shown
    shown = [previous, Self.level(remaining: remaining, rules: rules)].compactMap(\.self).max()
    guard let level = shown else {
      return nil
    }
    return WarningBanner(
      level: level,
      text: Self.text(level, remaining: remaining),
      // The countdown is too short to aim a click.
      offersStoppingPoint: level != .countdown,
      playsSound: level == .urgent && previous != .urgent
    )
  }
}
