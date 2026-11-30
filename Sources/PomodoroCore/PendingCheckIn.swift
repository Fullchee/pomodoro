public import Foundation

/// A lock-screen Check-in waiting to upload.
public struct PendingCheckIn: Codable, Equatable, Sendable {
  /// The ID the Journal uses to dedupe uploads.
  public var clientID: UUID
  /// The Check-in score, from 1 to 8.
  public var score: Int
  /// What I said I was doing.
  public var doing: String
  /// When the Check-in was made.
  public var at: Date
}
