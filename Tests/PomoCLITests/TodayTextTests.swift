import Foundation
import Testing

@testable import PomoCLI
@testable import PomodoroCore

internal struct TodayTextTests {
  @Test
  internal func todayTextNamesEachOutcomeWithoutBlame() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let sections = [SectionOutcome.done, .missed, .rested].map { outcome in
      DaySection(
        clientID: outcome.rawValue,
        task: "M2",
        label: "A",
        plannedMinutes: 25,
        startedAt: start,
        endedAt: start.addingTimeInterval(25 * 60),
        outcome: outcome
      )
    }
    let endings = Output.text(.today(sections)).split(separator: "\n").map { $0.split(separator: ", ").last }
    #expect(endings == ["done", "ran out of time", "rested"])
  }
}
