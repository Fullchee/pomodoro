import Foundation

/// The Journal's answer to `GET api/pomodoro/day/mac`: every device's sections on one Day.
///
/// Its events are left out: the Day timeline draws only sections.
internal struct DayAnswer: Decodable {
  internal struct Section: Decodable {
    internal var clientId: String
    internal var task: String
    internal var label: String
    internal var plannedMinutes: Int
    internal var startedAt: Date
    internal var endedAt: Date
    internal var outcome: String
  }

  internal var day: String
  internal var sections: [Section]

  /// The Worker sends only done and missed.
  internal var daySections: [DaySection] {
    sections.map { section in
      DaySection(
        clientID: section.clientId,
        task: section.task,
        label: section.label,
        plannedMinutes: section.plannedMinutes,
        startedAt: section.startedAt,
        endedAt: section.endedAt,
        outcome: section.outcome == SectionOutcome.missed.rawValue ? .missed : .done
      )
    }
  }
}
