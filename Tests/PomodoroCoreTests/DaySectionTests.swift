import Foundation
import Testing

@testable import PomodoroCore

/// `minutes(360)` is 9:00 AM in Toronto on 2027-01-15.
@Suite
internal struct DaySectionTests {
  private static let today = "2027-01-15"

  private static func journal(_ label: String, id: String, at start: Double) -> DaySection {
    DaySection(
      clientID: id,
      task: "Ship",
      label: label,
      plannedMinutes: 25,
      startedAt: minutes(start),
      endedAt: minutes(start + 25),
      outcome: .missed
    )
  }

  @Test
  internal func dayIsAGetForTheDay() {
    let request = JournalCall.day(Self.today).request(kJournalConfig)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path() == "/api/pomodoro/day/mac")
    #expect(request.url?.query() == "day=2027-01-15")
  }

  @Test
  internal func decodesTheJournalsDay() throws {
    let body = #"""
      {"day":"2027-01-15","sections":[{"clientId":"x1","device":"phone","task":"Ship","label":"Code",
      "plannedMinutes":25,"startedAt":"2027-01-15T14:00:00.000Z","endedAt":"2027-01-15T14:25:00.000Z",
      "outcome":"missed"}],"events":[{"clientId":"e1","device":"mac","at":"2027-01-15T14:00:00.000Z",
      "type":"break","detail":"5 min"}]}
      """#
    let sections = try #require(JournalCall.decodeDay(Data(body.utf8), day: Self.today)).daySections
    #expect(sections == [Self.journal("Code", id: "x1", at: 360)])
  }

  @Test(arguments: [#"{"day":"2027-01-14","sections":[]}"#, "<html>", #"{"day":"2027-01-15"}"#])
  internal func anotherDayOrGarbageIsNoAnswer(body: String) {
    #expect(JournalCall.decodeDay(Data(body.utf8), day: Self.today) == nil)
  }
}
