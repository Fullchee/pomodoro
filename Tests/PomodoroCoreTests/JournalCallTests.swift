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

  @Test(arguments: [(SectionOutcome.done, "done"), (.missed, "missed"), (.rested, "done")])
  internal func outcomesTheWorkerKnows(outcome: SectionOutcome, wire: String) {
    #expect(JournalCall.wireOutcome(outcome) == wire)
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

  @Test
  internal func busyIsAGetForTheDay() {
    let request = JournalCall.busy(day: "2027-01-15").request(kJournalConfig)
    #expect(request.httpMethod == "GET")
    #expect(request.httpBody == nil)
    #expect(request.url?.query() == "day=2027-01-15")
  }

  @Test
  internal func decodesBusyWithMilliseconds() {
    let body = #"{"status":"ok","busy":[{"start":"2027-01-15T15:00:00.000Z","end":"2027-01-15T16:00:00Z"}]}"#
    let busy = JournalCall.decodeBusy(Data(body.utf8), day: "2027-01-15")
    #expect(busy?.source == .ok)
    #expect(busy?.busy == [BusyInterval(start: minutes(420), end: minutes(480))])
  }

  @Test(arguments: [("not-connected", BusyTimes.Source.notConnected), ("unreachable", .unreachable)])
  internal func decodesCalendarTrouble(status: String, source: BusyTimes.Source) {
    let busy = JournalCall.decodeBusy(Data(#"{"status":"\#(status)"}"#.utf8), day: "d")
    #expect(busy == BusyTimes(day: "d", source: source))
  }

  @Test(arguments: [
    #"{"status":"unknown"}"#, #"{"status":"not-set-up"}"#, #"{"status":"weird"}"#, "<html>",
    #"{"status":"ok","busy":[{"start":"soon","end":"x"}]}"#,
  ])
  internal func garbageIsNotBusyTimes(body: String) {
    #expect(JournalCall.decodeBusy(Data(body.utf8), day: "d") == nil)
  }
}
