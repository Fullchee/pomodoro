import Foundation

/// Why a plan was rejected.
public enum PlanError: Error, Codable, Equatable, Sendable, CustomStringConvertible {
  case emptyLabel(index: Int)
  case noSections
  case overStormOrRainCap(index: Int, minutes: Int, cap: Int)
  case sectionTooLong(index: Int, minutes: Int)
  case sectionTooShort(index: Int, minutes: Int)

  /// A message saying which section broke which rule.
  public var description: String {
    let range = Rules.sectionMinutes
    switch self {
    case .noSections:
      return "A plan needs at least one section."

    case .sectionTooShort(let index, let minutes), .sectionTooLong(let index, let minutes):
      return "Section \(index + 1) is \(minutes) min; sections must be \(range.lowerBound)-\(range.upperBound) min."

    case .emptyLabel(let index):
      return "Section \(index + 1) needs a label."

    case .overStormOrRainCap(let index, let minutes, let cap):
      return "Section \(index + 1) is \(minutes) min; "
        + "today's newest Check-in is Storm or Rain, so sections are at most \(cap) min."
    }
  }
}
