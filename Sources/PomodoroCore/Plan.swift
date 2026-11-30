import Foundation

/// One unit of work. JSON shape matches `pomo plan`: `{"label": "...", "minutes": 20}`.
public struct PlannedSection: Codable, Equatable, Sendable {
  public var label: String
  public var minutes: Int

  public init(label: String, minutes: Int) {
    self.label = label
    self.minutes = minutes
  }
}

/// An ordered list of sections for one task: `{"task": "...", "sections": [...]}`.
public struct Plan: Codable, Equatable, Sendable {
  public static let untitled = "Untitled"

  public var task: String
  public var sections: [PlannedSection]

  public init(task: String, sections: [PlannedSection]) {
    self.task = task
    self.sections = sections
  }

  /// A manual session: a plan of one section.
  public static func single(minutes: Int = Rules.defaultSectionMinutes, label: String? = nil) -> Plan {
    let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let name = trimmed.isEmpty ? untitled : trimmed
    return Plan(task: name, sections: [PlannedSection(label: name, minutes: minutes)])
  }

  /// Rejects the whole plan on the first section that breaks a rule.
  public func validate() throws(PlanError) {
    if sections.isEmpty { throw .noSections }
    for (index, section) in sections.enumerated() {
      if section.minutes < Rules.sectionMinutes.lowerBound {
        throw .sectionTooShort(index: index, minutes: section.minutes)
      }
      if section.minutes > Rules.sectionMinutes.upperBound {
        throw .sectionTooLong(index: index, minutes: section.minutes)
      }
      if section.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        throw .emptyLabel(index: index)
      }
    }
  }
}

public enum PlanError: Error, Codable, Equatable, Sendable, CustomStringConvertible {
  case noSections
  case sectionTooShort(index: Int, minutes: Int)
  case sectionTooLong(index: Int, minutes: Int)
  case emptyLabel(index: Int)

  public var description: String {
    let range = Rules.sectionMinutes
    switch self {
    case .noSections:
      return "A plan needs at least one section."
    case .sectionTooShort(let index, let minutes), .sectionTooLong(let index, let minutes):
      return "Section \(index + 1) is \(minutes) min; sections must be \(range.lowerBound)-\(range.upperBound) min."
    case .emptyLabel(let index):
      return "Section \(index + 1) needs a label."
    }
  }
}
