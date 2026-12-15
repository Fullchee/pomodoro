import Foundation

/// An ordered list of sections for one task: `{"task": "...", "sections": [...]}`.
public struct Plan: Codable, Equatable, Sendable {
  /// The task the plan works on.
  public var task: String
  /// The sections, in the order they run.
  public var sections: [PlannedSection]

  /// Creates a plan from a task and its sections.
  public init(task: String, sections: [PlannedSection]) {
    self.task = task
    self.sections = sections
  }

  /// A manual or auto-started session: a plan of one section.
  ///
  /// A blank label fails `validate()`, so no session starts untitled.
  public static func single(label: String, minutes: Int = Rules.defaultSectionMinutes) -> Self {
    let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
    return Self(task: name, sections: [PlannedSection(label: name, minutes: minutes)])
  }

  /// Rejects the whole plan on the first section that breaks a rule.
  ///
  /// `maxMinutes` is today's Storm or Rain cap; only a plan the fixed rules accept hears about it.
  public func validate(maxMinutes: Int? = nil) throws(PlanError) {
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
    if let cap = maxMinutes, let index = sections.firstIndex(where: { $0.minutes > cap }) {
      throw .overStormOrRainCap(index: index, minutes: sections[index].minutes, cap: cap)
    }
  }
}
