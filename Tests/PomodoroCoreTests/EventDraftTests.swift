import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct EventDraftTests {
  @Test
  internal func trimsTheTitleAndEndsAfterTheLength() throws {
    let draft = try #require(EventDraft(title: "  Call Sam \n", start: minutes(60), minutes: 30))
    #expect(draft == EventDraft(title: "Call Sam", start: minutes(60), minutes: 30))
    #expect(draft.title == "Call Sam")
    #expect(draft.end == minutes(90))
  }

  @Test(arguments: ["", "   ", "\n"])
  internal func refusesABlankTitle(title: String) {
    #expect(EventDraft(title: title, start: minutes(60), minutes: 30) == nil)
  }

  @Test(arguments: [(0.0, 0.0), (1, 15), (14.5, 15), (15, 15), (16, 30)])
  internal func startsOnTheNextQuarterHour(now: Double, start: Double) {
    #expect(EventDraft.defaultStart(after: minutes(now)) == minutes(start))
  }
}
