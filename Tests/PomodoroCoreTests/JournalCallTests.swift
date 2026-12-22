import Foundation
import Testing

@testable import PomodoroCore

internal func json(_ request: URLRequest) throws -> [String: Any] {
  let body = try #require(request.httpBody)
  return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
}

@Suite
internal struct JournalCallTests {
  private func finishedSection() throws -> FinishedSection {
    FinishedSection(
      clientID: try #require(UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")),
      planID: try #require(UUID(uuidString: "00000000-0000-4000-8000-000000000001")),
      task: "Write M5",
      label: "Upload",
      plannedMinutes: 25,
      startedAt: kMorning,
      endedAt: minutes(25),
      outcome: .rested
    )
  }

  @Test
  internal func uploadBody() throws {
    let section = try finishedSection()
    let event = JournalEvent(
      clientID: section.planID,
      at: kMorning,
      type: "break",
      detail: String(repeating: "x", count: 3_000)
    )
    let request = JournalCall.upload(sections: [section], events: [event]).request(kJournalConfig)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path() == "/api/pomodoro/mac")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    let body = try json(request)
    #expect(body["device"] as? String == "mac")
    let sent = try #require((body["sections"] as? [[String: Any]])?.first)
    #expect(sent["clientId"] as? String == "6f9619ff-8b86-d011-b42d-00c04fc964ff")
    #expect(sent["focusPlanId"] as? String == "00000000-0000-4000-8000-000000000001")
    #expect(sent["startedAt"] as? String == "2027-01-15T08:00:00Z")
    #expect(sent["endedAt"] as? String == "2027-01-15T08:25:00Z")
    #expect(sent["outcome"] as? String == "done")
    #expect(sent["plannedMinutes"] as? Int == 25)
    let sentEvent = try #require((body["events"] as? [[String: Any]])?.first)
    #expect((sentEvent["detail"] as? String)?.count == 2_000)
    #expect(sentEvent["type"] as? String == "break")
  }

  /// The same Work session as each call that carries one sends it: an upload, then a Day timeline edit.
  private func sentSections(_ section: FinishedSection) throws -> [[String: Any]] {
    let upload = try json(JournalCall.upload(sections: [section], events: []).request(kJournalConfig))
    let edit = SectionEdit.saved(DaySection(section), planID: section.planID)
    let edits = try json(JournalCall.edits([edit]).request(kJournalConfig))
    return try #require(upload["sections"] as? [[String: Any]]) + #require(edits["saved"] as? [[String: Any]])
  }

  @Test(arguments: [(SectionOutcome.done, "done"), (.missed, "missed"), (.rested, "done")])
  internal func outcomesTheWorkerKnows(outcome: SectionOutcome, wire: String) throws {
    var section = try finishedSection()
    section.outcome = outcome
    #expect(try sentSections(section).map { $0["outcome"] as? String } == [wire, wire])
  }

  @Test(arguments: [(3, 10), (25, 25), (2_000, 1_440)])
  internal func plannedLengthsTheWorkerTakes(planned: Int, wire: Int) throws {
    var section = try finishedSection()
    section.plannedMinutes = planned
    #expect(try sentSections(section).map { $0["plannedMinutes"] as? Int } == [wire, wire])
  }

  @Test
  internal func sectionTextIsClippedToTheWorkersCap() throws {
    var section = try finishedSection()
    section.task = String(repeating: "t", count: 250)
    section.label = String(repeating: "l", count: 250)
    let sent = try sentSections(section)
    #expect(sent.map { ($0["task"] as? String)?.count } == [200, 200])
    #expect(sent.map { ($0["label"] as? String)?.count } == [200, 200])
  }

  @Test
  internal func claimSendsANullEndAndClampsTheBreak() throws {
    let section = try finishedSection()
    let claim = NowClaim(
      clientID: section.clientID,
      label: String(repeating: "l", count: 250),
      plannedMinutes: 25,
      breakMinutes: 90,
      startedAt: kMorning,
      endedAt: nil,
      sendAfter: nil
    )
    let request = JournalCall.claim(claim).request(kJournalConfig)
    #expect(request.url?.path() == "/api/pomodoro/now/mac")
    let body = try json(request)
    #expect(body["endedAt"] is NSNull)
    #expect(body["breakMinutes"] as? Int == 60)
    #expect((body["label"] as? String)?.count == 200)
    #expect(body["device"] as? String == "mac")
    #expect(body["sendAfter"] == nil)
  }

  @Test
  internal func claimWithAnEnd() throws {
    let section = try finishedSection()
    let claim = NowClaim(
      clientID: section.clientID,
      label: "A",
      plannedMinutes: 25,
      breakMinutes: 0,
      startedAt: kMorning,
      endedAt: minutes(10),
      sendAfter: nil
    )
    let body = try json(JournalCall.claim(claim).request(kJournalConfig))
    #expect(body["endedAt"] as? String == "2027-01-15T08:10:00Z")
    #expect(body["breakMinutes"] as? Int == 1)
  }

  @Test
  internal func checkInBody() throws {
    let section = try finishedSection()
    let checkIn = PendingCheckIn(clientID: section.clientID, score: 3, doing: "Upload", at: kMorning)
    let request = JournalCall.checkIn(checkIn).request(kJournalConfig)
    #expect(request.url?.path() == "/api/check-ins/mac")
    let body = try json(request)
    #expect(body["score"] as? Int == 3)
    #expect(body["doing"] as? String == "Upload")
    #expect(body["zone"] == nil)
    #expect(body["clientId"] as? String == "6f9619ff-8b86-d011-b42d-00c04fc964ff")
  }
}
