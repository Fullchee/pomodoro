/// Text the menu bar and lock screen show. Kept here so it stays testable without AppKit.
public enum Display {
  /// `m:ss`, rounding up so the countdown reads 0:00 only when time is up.
  public static func clock(_ duration: Duration) -> String {
    let seconds = wholeSeconds(duration)
    let minutes = seconds / 60
    let rest = seconds % 60
    return "\(minutes):\(rest < 10 ? "0" : "")\(rest)"
  }

  public static func menuTitle(phase: Phase, remaining: Duration?) -> String {
    guard let remaining else { return "Pomodoro" }
    switch phase {
    case .onBreak: return "Break \(clock(remaining))"
    case .callHold: return "Call \(clock(remaining))"
    case .idle, .working, .warning: return clock(remaining)
    }
  }

  /// Seconds left, rounded up and never negative.
  public static func wholeSeconds(_ duration: Duration) -> Int {
    Int((max(duration.nanoseconds, 0) + 999_999_999) / 1_000_000_000)
  }

  public static func lockLines(label: String, outcome: SectionOutcome?, remaining: Duration) -> [String] {
    var lines = ["Break", clock(remaining), label]
    if outcome == .missed { lines.append("Section ran out of time") }
    return lines
  }

  public static let checkInPrompt = "How are you? Storm to Sun"

  /// One button per score, each named for its zone: "1 Storm" to "8 Sun".
  public static let checkInChoices: [(score: Int, title: String)] = CheckInZone.scores.map { score in
    (score, "\(score) \(CheckInZone(score: score)!.title)")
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
