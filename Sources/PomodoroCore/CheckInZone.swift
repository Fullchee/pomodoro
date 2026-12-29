import Foundation

/// The Storm to Sun scale.
///
/// The Journal derives the zone from the 1-8 score the same way.
public enum CheckInZone: String, Codable, CaseIterable, Equatable, Sendable {
  // swiftlint:disable:next sorted_enum_cases
  case storm, rain, cloud, sun  // allCases runs the scale from Storm to Sun; scores index into it

  /// The Check-in scores, from 1 (Storm) to 8 (Sun).
  public static let scores = 1...8

  /// Each zone covers two consecutive scores.
  private static let scoresPerZone = 2

  /// The zone's name for display, such as "Storm".
  public var title: String { rawValue.capitalized }

  /// Storm and Rain cap Work sessions and lengthen Breaks.
  public var isStormOrRain: Bool { self == .storm || self == .rain }

  /// Creates the zone for a score, or nil when the score is out of range.
  public init?(score: Int) {
    guard Self.scores.contains(score) else {
      return nil
    }
    self = Self.allCases[(score - 1) / Self.scoresPerZone]
  }
}
