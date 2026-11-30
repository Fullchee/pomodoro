/// Text the menu bar and lock screen show. Kept here so it stays testable without AppKit.
public enum Display {
  /// `m:ss`, rounding up so the countdown reads 0:00 only when time is up.
  public static func clock(_ duration: Duration) -> String {
    let nanos = max(duration.nanoseconds, 0)
    let seconds = (nanos + 999_999_999) / 1_000_000_000
    let minutes = seconds / 60
    let rest = seconds % 60
    return "\(minutes):\(rest < 10 ? "0" : "")\(rest)"
  }

  public static func menuTitle(phase: Phase, remaining: Duration?) -> String {
    guard let remaining else { return "Pomodoro" }
    return phase == .onBreak ? "Break \(clock(remaining))" : clock(remaining)
  }

  public static func lockLines(for rest: ActiveBreak, remaining: Duration) -> [String] {
    var lines = ["Break", clock(remaining), rest.section.label]
    if rest.outcome == .missed { lines.append("Section ran out of time") }
    return lines
  }

  public static func warningText(_ level: WarningLevel, remaining: Duration) -> String? {
    switch level {
    case .none: nil
    case .notice: "Break in \(clock(remaining)). Wrap up."
    case .urgent: "Break in \(clock(remaining)). Save your work now."
    case .countdown: "Locking in \(clock(remaining))"
    }
  }
}
