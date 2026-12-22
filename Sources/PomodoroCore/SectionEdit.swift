import Foundation

/// A change made on the Break lock's Day timeline, waiting for the Journal.
internal enum SectionEdit: Codable, Equatable, Sendable {
  case deleted(clientID: String)
  /// A new section, or a changed copy of one from any device; `planID` is known only for this Mac's own.
  case saved(DaySection, planID: UUID?)

  internal var clientID: String {
    switch self {
    case .saved(let section, _):
      section.clientID

    case .deleted(let clientID):
      clientID
    }
  }

  /// `sections` with each edit applied in order, by start time; the last of several copies of a section wins.
  internal static func apply(_ edits: [Self], to sections: [DaySection]) -> [DaySection] {
    var byID = Dictionary(sections.map { ($0.clientID, $0) }) { _, newer in newer }
    for edit in edits {
      switch edit {
      case .saved(let section, _):
        byID[section.clientID] = section

      case .deleted(let clientID):
        byID[clientID] = nil
      }
    }
    return byID.values.sorted { ($0.startedAt, $0.clientID) < ($1.startedAt, $1.clientID) }
  }
}
