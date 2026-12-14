/// Why a section that ran out waits in CallHold.
public enum HoldReason: String, Codable, Equatable, Sendable {
  case call
  /// A Held meeting is on: a busy event whose title contains a Meeting pattern.
  case meeting
}
