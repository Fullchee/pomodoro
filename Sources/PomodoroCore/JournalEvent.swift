public import Foundation

/// A timeline or tamper event for the Journal, such as `break`, `call-hold` or `tamper-app-killed`.
public struct JournalEvent: Codable, Equatable, Sendable {
  /// The ID the Journal uses to dedupe uploads.
  public var clientID: UUID
  /// When the event happened.
  public var at: Date
  /// The event type, such as `break`.
  public var type: String
  /// More about the event.
  public var detail: String
}
