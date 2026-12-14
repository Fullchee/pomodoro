/// Whether a Held meeting can still hold today's break, for `pomo status` and agents.
public enum MeetingHoldToday: String, Codable, Equatable, Sendable {
  /// No Meeting patterns, so no meeting holds a break.
  case off
  case unused
  case used
}
