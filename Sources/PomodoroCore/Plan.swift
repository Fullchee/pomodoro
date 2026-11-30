import Foundation

/// An ordered list of sections for one task: `{"task": "...", "sections": [...]}`.
public struct Plan: Codable, Equatable, Sendable {
  /// The task and label used when none is given.
  public static let untitled = "Untitled"

  /// The task the plan works on.
  public var task: String
  /// The sections, in the order they run.
  public var sections: [PlannedSection]

  /// Creates a plan from a task and its sections.
  public init(task: String, sections: [PlannedSection]) {
    self.task = task
    self.sections = sections
  }

  /// A manual session: a plan of one section.
  public static func single(minutes: Int = Rules.defaultSectionMinutes, label: String? = nil) -> Self {
    let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let name = trimmed.isEmpty ? untitled : trimmed
    return Self(task: name, sections: [PlannedSection(label: name, minutes: minutes)])
  }

  /// Storm or Rain today: rejects the plan when a section runs past the cap.
  public func validate(stormOrRainCap cap: Int) throws(PlanError) {
    if let index = sections.firstIndex(where: { $0.minutes > cap }) {
      throw .overStormOrRainCap(index: index, minutes: sections[index].minutes, cap: cap)
    }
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
