import Foundation
@testable import PomodoroCore
import Testing

let journalConfig = JournalConfig(
  baseURL: URL(string: "https://journal.example.dev")!, device: "mac", clientID: "id.access", clientSecret: "shh")

/// 2027-01-15T08:00:00Z, 03:00 in Toronto.
let morning = Date(timeIntervalSince1970: 1_800_000_000)

func minutes(_ count: Double, after date: Date = morning) -> Date {
  date.addingTimeInterval(count * 60)
}

func json(_ request: URLRequest) throws -> [String: Any] {
  let body = try #require(request.httpBody)
  return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
}

struct JournalConfigTests {
  @Test func aFullHTTPSConfigIsValid() throws {
    try journalConfig.validate()
  }

  @Test func onlyHTTPS() {
    var config = journalConfig
    config.baseURL = URL(string: "http://journal.example.dev")!
    #expect(throws: DaemonError.invalidJournal("The Journal URL must be https: http://journal.example.dev")) {
      try config.validate()
    }
  }

  @Test(arguments: ["mac", "work-mac", "m2", String(repeating: "a", count: 40)])
  func acceptsDeviceNames(name: String) {
    #expect(JournalConfig.isDeviceName(name))
  }

  @Test(arguments: ["", "-mac", "Mac", "my mac", "mac_2", String(repeating: "a", count: 41)])
  func refusesDeviceNames(name: String) throws {
    #expect(!JournalConfig.isDeviceName(name))
    var config = journalConfig
    config.device = name
    #expect(throws: DaemonError.self) { try config.validate() }
  }

  @Test(arguments: [("", "shh"), ("id", "")])
  func needsTheWholeToken(id: String, secret: String) {
    var config = journalConfig
    config.clientID = id
    config.clientSecret = secret
    #expect(throws: DaemonError.invalidJournal("The Access service token needs both the client id and the secret.")) {
      try config.validate()
    }
  }

  @Test func requestsCarryTheServiceToken() {
    let request = journalConfig.request("GET", "api/plan/busy/mac", query: [URLQueryItem(name: "day", value: "2027-01-15")])
    #expect(request.url?.absoluteString == "https://journal.example.dev/api/plan/busy/mac?day=2027-01-15")
    #expect(request.value(forHTTPHeaderField: "CF-Access-Client-Id") == "id.access")
    #expect(request.value(forHTTPHeaderField: "CF-Access-Client-Secret") == "shh")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == nil)
  }
}

struct CheckInZoneTests {
  @Test(arguments: [
    (1, CheckInZone.storm), (2, .storm), (3, .rain), (4, .rain), (5, .cloud), (6, .cloud), (7, .sun), (8, .sun),
  ])
  func scoreGivesTheZone(score: Int, zone: CheckInZone) {
    #expect(CheckInZone(score: score) == zone)
  }

  @Test(arguments: [0, 9, -1])
  func outOfRangeHasNoZone(score: Int) {
    #expect(CheckInZone(score: score) == nil)
  }

  @Test func onlyStormAndRainCap() {
    #expect(CheckInZone.allCases.filter(\.capsSections) == [.storm, .rain])
    #expect(CheckInZone.cloud.title == "Cloud")
  }

  @Test func theCapLowersButNeverRaises() throws {
    #expect(Rules().maxSectionMinutes(zone: nil) == 45)
    #expect(Rules().maxSectionMinutes(zone: .sun) == 45)
    #expect(Rules().maxSectionMinutes(zone: .rain) == 25)
    let generous = try Rules().setting("stormOrRainCapMinutes", to: 45)
    #expect(generous.maxSectionMinutes(zone: .storm) == 45)
  }
}

struct JournalDayTests {
  @Test func usesTorontoMidnight() {
    #expect(JournalDay.of(morning) == "2027-01-15")
    // 04:59Z is still the evening before in Toronto.
    #expect(JournalDay.of(Date(timeIntervalSince1970: 1_799_989_140)) == "2027-01-14")
  }
}

struct BusyTimesTests {
  private let busy = BusyTimes(
    day: "2027-01-15", source: .ok,
    busy: [
      BusyInterval(start: minutes(-120), end: minutes(-60)),
      BusyInterval(start: minutes(60), end: minutes(90)),
    ])

  @Test func noEventNowRunsTheBase() {
    #expect(busy.autoStartMinutes(at: morning, base: 25, gapMinutes: 5) == 25)
  }

  @Test func anEventNowBlocksAutoStart() {
    #expect(busy.autoStartMinutes(at: minutes(70), base: 25, gapMinutes: 5) == nil)
  }

  @Test func clipsToEndBeforeTheNextEvent() {
    #expect(busy.autoStartMinutes(at: minutes(40), base: 25, gapMinutes: 5) == 15)
  }

  @Test func tooCloseToAnEventForTheShortestSection() {
    #expect(busy.autoStartMinutes(at: minutes(46), base: 25, gapMinutes: 5) == nil)
  }

  @Test func anotherDaysTimesMeanNoEvent() {
    let stale = BusyTimes(day: "2027-01-14", source: .ok, busy: [BusyInterval(start: minutes(-1), end: minutes(60))])
    #expect(stale.autoStartMinutes(at: morning, base: 20, gapMinutes: 5) == 20)
  }
}

struct JournalCallTests {
  private let section = FinishedSection(
    clientID: UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!,
    planID: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, task: "Write M5", label: "Upload",
    plannedMinutes: 25, startedAt: morning, endedAt: minutes(25), outcome: .rested)

  @Test func uploadBody() throws {
    let event = JournalEvent(clientID: section.planID, at: morning, type: "break", detail: String(repeating: "x", count: 3000))
    let request = JournalCall.upload(sections: [section], events: [event]).request(journalConfig)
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
    #expect((sentEvent["detail"] as? String)?.count == 2000)
    #expect(sentEvent["type"] as? String == "break")
  }

  @Test(arguments: [(SectionOutcome.done, "done"), (.missed, "missed"), (.rested, "done")])
  func outcomesTheWorkerKnows(outcome: SectionOutcome, wire: String) {
    #expect(JournalCall.wireOutcome(outcome) == wire)
  }

  @Test func claimSendsANullEndAndClampsTheBreak() throws {
    let claim = NowClaim(
      clientID: section.clientID, label: String(repeating: "l", count: 250), plannedMinutes: 25, breakMinutes: 90,
      startedAt: morning, endedAt: nil, sendAfter: nil)
    let request = JournalCall.claim(claim).request(journalConfig)
    #expect(request.url?.path() == "/api/pomodoro/now/mac")
    let body = try json(request)
    #expect(body["endedAt"] is NSNull)
    #expect(body["breakMinutes"] as? Int == 60)
    #expect((body["label"] as? String)?.count == 200)
    #expect(body["device"] as? String == "mac")
    #expect(body["sendAfter"] == nil)
  }

  @Test func claimWithAnEnd() throws {
    let claim = NowClaim(
      clientID: section.clientID, label: "A", plannedMinutes: 25, breakMinutes: 0, startedAt: morning,
      endedAt: minutes(10), sendAfter: nil)
    let body = try json(JournalCall.claim(claim).request(journalConfig))
    #expect(body["endedAt"] as? String == "2027-01-15T08:10:00Z")
    #expect(body["breakMinutes"] as? Int == 1)
  }

  @Test func checkInBody() throws {
    let checkIn = PendingCheckIn(clientID: section.clientID, score: 3, doing: "Upload", at: morning)
    let request = JournalCall.checkIn(checkIn).request(journalConfig)
    #expect(request.url?.path() == "/api/check-ins/mac")
    let body = try json(request)
    #expect(body["score"] as? Int == 3)
    #expect(body["doing"] as? String == "Upload")
    #expect(body["zone"] == nil)
    #expect(body["clientId"] as? String == "6f9619ff-8b86-d011-b42d-00c04fc964ff")
  }

  @Test func busyIsAGetForTheDay() {
    let request = JournalCall.busy(day: "2027-01-15").request(journalConfig)
    #expect(request.httpMethod == "GET")
    #expect(request.httpBody == nil)
    #expect(request.url?.query() == "day=2027-01-15")
  }

  @Test func decodesBusyWithMilliseconds() {
    let body = #"{"status":"ok","busy":[{"start":"2027-01-15T15:00:00.000Z","end":"2027-01-15T16:00:00Z"}]}"#
    let busy = JournalCall.decodeBusy(Data(body.utf8), day: "2027-01-15")
    #expect(busy?.source == .ok)
    #expect(busy?.busy == [BusyInterval(start: minutes(420), end: minutes(480))])
  }

  @Test(arguments: [("not-connected", BusyTimes.Source.notConnected), ("unreachable", .unreachable)])
  func decodesCalendarTrouble(status: String, source: BusyTimes.Source) {
    let busy = JournalCall.decodeBusy(Data(#"{"status":"\#(status)"}"#.utf8), day: "d")
    #expect(busy == BusyTimes(day: "d", source: source))
  }

  @Test(arguments: [
    #"{"status":"unknown"}"#, #"{"status":"weird"}"#, "<html>", #"{"status":"ok","busy":[{"start":"soon","end":"x"}]}"#,
  ])
  func garbageIsNotBusyTimes(body: String) {
    #expect(JournalCall.decodeBusy(Data(body.utf8), day: "d") == nil)
  }
}

struct PlanContextTests {
  @Test func onlyTodaysBusyTimesCount() {
    let status = Status(Timeline(), at: MonotonicInstant(nanoseconds: 0))
    let stale = BusyTimes(day: "2027-01-14", source: .ok, busy: [BusyInterval(start: morning, end: minutes(30))])
    let context = PlanContext(now: morning, busy: stale, zone: .storm, rules: Rules(), status: status, history: [])
    #expect(context.calendar == .unknown)
    #expect(context.busy.isEmpty)
    #expect(context.day == "2027-01-15")
    #expect(context.maxSectionMinutes == 25)
    #expect(context.minSectionMinutes == 10)
  }

  @Test func historyShowsPlannedAndActual() {
    let finished = FinishedSection(
      clientID: UUID(), planID: UUID(), task: "T", label: "L", plannedMinutes: 25, startedAt: morning,
      endedAt: minutes(18.4), outcome: .done)
    let context = PlanContext(
      now: morning, busy: BusyTimes(day: "2027-01-15", source: .ok), zone: nil, rules: Rules(),
      status: Status(Timeline(), at: MonotonicInstant(nanoseconds: 0)), history: [finished])
    #expect(context.calendar == .ok)
    #expect(context.maxSectionMinutes == 45)
    #expect(context.history.first?.actualMinutes == 18)
    #expect(context.history.first?.plannedMinutes == 25)
  }

  @Test func historyLeavesOutSectionsOverThirtyDaysOld() {
    let old = FinishedSection(
      clientID: UUID(), planID: UUID(), task: "T", label: "Old", plannedMinutes: 25, startedAt: minutes(-31 * 24 * 60),
      endedAt: minutes(-31 * 24 * 60 + 25), outcome: .done)
    let context = PlanContext(
      now: morning, busy: BusyTimes(day: "2027-01-15", source: .ok), zone: nil, rules: Rules(),
      status: Status(Timeline(), at: MonotonicInstant(nanoseconds: 0)), history: [old])
    #expect(context.history.isEmpty)
  }
}
