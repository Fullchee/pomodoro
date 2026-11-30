/// What the timeline is doing now.
public enum TimelineState: Codable, Equatable, Sendable {
  /// The section ran out during a call; the break waits for the call to end or the cap.
  case callHold(ActiveSection)
  case idle
  case onBreak(ActiveBreak)
  case working(ActiveSection)
}
