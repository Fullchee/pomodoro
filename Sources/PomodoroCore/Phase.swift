/// What the menu bar and lock show.
///
/// Warning is working with the warning lead or less left.
public enum Phase: String, Codable, Equatable, Sendable {
  case callHold = "callHold"
  case idle
  /// A CallHold for a Held meeting, so the menu bar and `pomo status` can say "meeting".
  case meetingHold = "meetingHold"
  case onBreak = "break"
  case warning
  case working
}
