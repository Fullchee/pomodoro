public import Foundation

/// This Mac's claim on the shared timeline, sent at the start and again with `endedAt` at the end.
public struct NowClaim: Codable, Equatable, Sendable {
  /// The ID the Journal uses to dedupe uploads.
  public var clientID: UUID
  /// The section's label.
  public var label: String
  /// The minutes the section is planned to run.
  public var plannedMinutes: Int
  /// The minutes of the break after the section.
  public var breakMinutes: Int
  /// When the section started.
  public var startedAt: Date
  /// When the section ended, or nil while it runs.
  public var endedAt: Date?
  /// An auto-started section can still be replaced, so its claim waits out the takeover window.
  public var sendAfter: Date?
}
