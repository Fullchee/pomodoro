import Foundation
import Testing

@testable import PomodoroCore

/// `minutes(360)` is 9:00 AM in Toronto on 2027-01-15; `at(0)` lines up with `kMorning`.
@Suite
internal struct JournalPassTests {
  private struct WireSection: Encodable {
    var clientId: String
    var task: String
    var label: String
    var plannedMinutes: Int
    var startedAt: Date
    var endedAt: Date
    var outcome: String
  }

  private struct WireDay: Encodable {
    var day: String
    var sections: [WireSection]
  }

  private static let today = "2027-01-15"
  private static let start = at(0)
  private static let phoneDay = Data(
    #"""
    {"day":"2027-01-15","sections":[{"clientId":"p","device":"phone","task":"Read","label":"Phone",
    "plannedMinutes":25,"startedAt":"2027-01-15T14:40:00.000Z","endedAt":"2027-01-15T15:05:00.000Z",
    "outcome":"done"}],"events":[]}
    """#.utf8
  )

  private static func section(_ label: String, id: String, at start: Double) -> DaySection {
    DaySection(
      clientID: id,
      task: "Ship",
      label: label,
      plannedMinutes: 25,
      startedAt: minutes(start),
      endedAt: minutes(start + 25),
      outcome: .done
    )
  }

  /// A pass whose Day timeline holds `sections`: the Journal answered a Day read with them.
  private static func answered(_ sections: [DaySection]) -> JournalPass {
    let wire = sections.map { section in
      WireSection(
        clientId: section.clientID,
        task: section.task,
        label: section.label,
        plannedMinutes: section.plannedMinutes,
        startedAt: section.startedAt,
        endedAt: section.endedAt,
        outcome: "done"
      )
    }
    let body = JournalCall.encode(WireDay(day: today, sections: wire))
    var pass = JournalPass()
    var queue = JournalSync()
    _ = pass.finished(.day(today), HTTPResponse(status: 200, body: body), at: start, queue: &queue)
    return pass
  }

  private static func labels(_ pass: JournalPass, _ queue: JournalSync = JournalSync()) -> [String] {
    pass.sections(queue, day: today).map(\.label)
  }

  private static func calls(
    _ pass: inout JournalPass,
    _ queue: JournalSync,
    at now: MonotonicInstant,
    onBreak: Bool
  ) -> [JournalCall] {
    pass.calls(queue, at: now, wall: minutes(360), onBreak: onBreak)
  }

  @Test
  internal func onABreakTheDayIsReadLastThenOncePerRefresh() {
    var pass = JournalPass()
    let queue = started()
    #expect(Self.calls(&pass, queue, at: Self.start, onBreak: true).last == .day(Self.today))
    #expect(
      !Self.calls(&pass, queue, at: Self.start + JournalPass.dayRefresh - .seconds(1), onBreak: true)
        .contains(.day(Self.today)))
    #expect(Self.calls(&pass, queue, at: Self.start + JournalPass.dayRefresh, onBreak: true).last == .day(Self.today))
  }

  @Test
  internal func outsideABreakTheDayIsNotRead() {
    var pass = JournalPass()
    let queue = started()
    #expect(Self.calls(&pass, queue, at: Self.start, onBreak: false) == queue.due(at: minutes(360)))
  }

  @Test(arguments: [nil, 401, 403, 409, 503])
  internal func noAnswerOrAFailingStatusBacksOffForAMinute(status: Int?) throws {
    var pass = JournalPass()
    var queue = started()
    let claim = try #require(Self.calls(&pass, queue, at: Self.start, onBreak: false).first)
    let step = pass.finished(claim, status.map { HTTPResponse(status: $0) }, at: Self.start, queue: &queue)
    #expect(step == .backOff)
    #expect(claims(queue.due(at: minutes(360))).count == 1)
    #expect(Self.calls(&pass, queue, at: Self.start + JournalPass.retry - .seconds(1), onBreak: true).isEmpty)
    #expect(!Self.calls(&pass, queue, at: Self.start + JournalPass.retry, onBreak: false).isEmpty)
  }

  @Test
  internal func aSentCallLeavesTheQueue() throws {
    var pass = JournalPass()
    var queue = started()
    let claim = try #require(Self.calls(&pass, queue, at: Self.start, onBreak: false).first)
    #expect(pass.finished(claim, HTTPResponse(status: 204), at: Self.start, queue: &queue) == .next)
    #expect(claims(queue.due(at: minutes(360))).isEmpty)
  }

  @Test
  internal func aBadRequestIsRefusedAndDropped() throws {
    var pass = JournalPass()
    var queue = started()
    let claim = try #require(Self.calls(&pass, queue, at: Self.start, onBreak: false).first)
    #expect(pass.finished(claim, HTTPResponse(status: 400), at: Self.start, queue: &queue) == .refused)
    #expect(claims(queue.due(at: minutes(360))).isEmpty)
    #expect(!Self.calls(&pass, queue, at: Self.start, onBreak: true).isEmpty)
  }

  @Test
  internal func retryNowEndsTheBackOff() throws {
    var pass = JournalPass()
    var queue = started()
    let claim = try #require(Self.calls(&pass, queue, at: Self.start, onBreak: false).first)
    _ = pass.finished(claim, nil, at: Self.start, queue: &queue)
    pass.retryNow()
    #expect(!Self.calls(&pass, queue, at: Self.start, onBreak: false).isEmpty)
  }

  @Test
  internal func aDayAnswerFillsTheTimeline() {
    var pass = JournalPass()
    var queue = JournalSync()
    let step = pass.finished(
      .day(Self.today), HTTPResponse(status: 200, body: Self.phoneDay), at: Self.start, queue: &queue
    )
    #expect(step == .next)
    #expect(Self.labels(pass) == ["Phone"])
  }

  @Test(arguments: [nil, 404, 503])
  internal func aFailedDayReadKeepsGoingAndKeepsTheLastAnswer(status: Int?) {
    var pass = Self.answered([Self.section("Old", id: "o", at: 380)])
    var queue = JournalSync()
    let step = pass.finished(.day(Self.today), status.map { HTTPResponse(status: $0) }, at: Self.start, queue: &queue)
    #expect(step == .next)
    #expect(Self.labels(pass) == ["Old"])
    #expect(!Self.calls(&pass, started(), at: Self.start, onBreak: false).isEmpty)
  }

  @Test
  internal func pendingEditsWinOverTheAnswerAndOtherDaysDrop() throws {
    let pass = Self.answered([Self.section("Phone", id: "p", at: 400), Self.section("Old", id: "o", at: 380)])
    var queue = JournalSync()
    _ = try queue.save(Self.section("Renamed", id: "p", at: 400), now: minutes(500))
    #expect(Self.labels(pass, queue) == ["Old", "Renamed"])
    _ = queue.delete(clientID: "p")
    #expect(Self.labels(pass, queue) == ["Old"])
  }

  @Test
  internal func thisMacsCopyWinsOverTheAnswer() {
    var queue = started("Mac", minutes: 25, autoStarted: false, at: minutes(360))
    record(.sectionEnded(label: "Mac", outcome: .done, at: at(385)), in: &queue)
    let mac = queue.history.map(\.clientID.wireID)
    let pass = Self.answered(mac.map { Self.section("Journal", id: $0, at: 360) })
    #expect(Self.labels(pass, queue) == ["Mac"])
  }

  @Test
  internal func anUploadedSaveOutlivesTheStaleAnswer() {
    var pass = Self.answered([Self.section("Phone", id: "p", at: 400)])
    pass.edited(.saved(Self.section("Renamed", id: "p", at: 400), planID: nil))
    pass.edited(.saved(Self.section("Added", id: "a", at: 300), planID: nil))
    #expect(Self.labels(pass) == ["Added", "Renamed"])
  }

  @Test
  internal func anUploadedDeleteOutlivesTheStaleAnswer() {
    var pass = Self.answered([Self.section("Phone", id: "p", at: 400)])
    pass.edited(.deleted(clientID: "p"))
    #expect(Self.labels(pass).isEmpty)
  }
}
