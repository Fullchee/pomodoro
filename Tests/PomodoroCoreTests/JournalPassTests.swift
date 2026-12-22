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

  /// The Journal answers a Day read with `sections`.
  private static func answer(_ sections: [DaySection], to pass: inout JournalPass, queue: inout JournalSync) {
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
    _ = pass.finished(.day(today), HTTPResponse(status: 200, body: body), at: start, queue: &queue)
  }

  /// A pass whose Day timeline holds `sections`.
  private static func answered(_ sections: [DaySection]) -> JournalPass {
    var pass = JournalPass()
    var queue = JournalSync()
    answer(sections, to: &pass, queue: &queue)
    return pass
  }

  /// The Journal takes every call due, without a new Day read.
  private static func upload(_ pass: inout JournalPass, _ queue: inout JournalSync) {
    for call in calls(&pass, queue, at: start, onBreak: false) {
      _ = pass.finished(call, HTTPResponse(status: 200), at: start, queue: &queue)
    }
  }

  /// This Mac's queue after its Work session `label` ran for 25 minutes from `start`.
  private static func finished(_ label: String, at start: Double) -> JournalSync {
    var queue = started(label, minutes: 25, autoStarted: false, at: minutes(start))
    record(.sectionEnded(label: label, outcome: .done, breakMinutes: 5, at: at(start + 25)), in: &queue)
    return queue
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
  internal func waitingEditsWinOverANewAnswerAndOtherDaysDrop() throws {
    let journal = [Self.section("Phone", id: "p", at: 400), Self.section("Old", id: "o", at: 380)]
    let yesterday = Self.section("Yesterday", id: "y", at: -600)
    var pass = JournalPass()
    var queue = JournalSync()
    try pass.save(Self.section("Renamed", id: "p", at: 400), now: minutes(500), queue: &queue)
    Self.answer(journal + [yesterday], to: &pass, queue: &queue)
    #expect(Self.labels(pass, queue) == ["Old", "Renamed"])
    pass.delete(clientID: "p", queue: &queue)
    Self.answer(journal, to: &pass, queue: &queue)
    #expect(Self.labels(pass, queue) == ["Old"])
  }

  @Test
  internal func thisMacsCopyWinsOverTheAnswer() {
    let queue = Self.finished("Mac", at: 360)
    let mac = queue.history.map(\.clientID.wireID)
    let pass = Self.answered(mac.map { Self.section("Journal", id: $0, at: 360) })
    #expect(Self.labels(pass, queue) == ["Mac"])
  }

  @Test
  internal func everyDevicesSectionsShowByStartWithoutThisMacsOtherDays() {
    var queue = Self.finished("Mac", at: 390)
    queue.history += Self.finished("Yesterday", at: -600).history
    let pass = Self.answered([Self.section("Late", id: "l", at: 420), Self.section("Early", id: "e", at: 360)])
    #expect(Self.labels(pass, queue) == ["Early", "Mac", "Late"])
  }

  @Test
  internal func anUploadedSaveOutlivesTheStaleAnswer() throws {
    var pass = Self.answered([Self.section("Phone", id: "p", at: 400)])
    var queue = JournalSync()
    try pass.save(Self.section("Renamed", id: "p", at: 400), now: minutes(500), queue: &queue)
    try pass.save(Self.section("Added", id: "a", at: 300), now: minutes(500), queue: &queue)
    Self.upload(&pass, &queue)
    #expect(queue.edits.isEmpty)
    #expect(Self.labels(pass, queue) == ["Added", "Renamed"])
  }

  @Test
  internal func anUploadedDeleteOutlivesTheStaleAnswer() {
    var pass = Self.answered([Self.section("Phone", id: "p", at: 400)])
    var queue = JournalSync()
    pass.delete(clientID: "p", queue: &queue)
    #expect(queue.edits == [.deleted(clientID: "p")])
    Self.upload(&pass, &queue)
    #expect(queue.edits.isEmpty)
    #expect(Self.labels(pass, queue).isEmpty)
  }

  @Test
  internal func anEditChangedWhileSendingStaysForTheNextPass() throws {
    var pass = JournalPass()
    var queue = JournalSync()
    try pass.save(Self.section("Code", id: "c", at: 300), now: minutes(500), queue: &queue)
    let sent = Self.calls(&pass, queue, at: Self.start, onBreak: false)
    let review = Self.section("Review", id: "c", at: 300)
    try pass.save(review, now: minutes(500), queue: &queue)
    for call in sent {
      _ = pass.finished(call, HTTPResponse(status: 200), at: Self.start, queue: &queue)
    }
    #expect(queue.edits == [.saved(review, planID: nil)])
  }

  @Test
  internal func aSavedSectionIsTrimmedInTheQueueAndInThisMacsCopy() throws {
    var pass = JournalPass()
    var queue = started()
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(20)), in: &queue)
    var own = try #require(queue.history.first.map(DaySection.init))
    own.label = "  Review "
    own.task = " PR\n"
    try pass.save(own, now: minutes(30), queue: &queue)
    own.label = "Review"
    own.task = "PR"
    #expect(queue.edits == [.saved(own, planID: queue.history.first?.planID)])
    #expect(queue.history.map(\.label) == ["Review"])
  }

  @Test
  internal func aSectionMustHaveALabelAndFitInTodaysPast() {
    let cases = [
      DaySection.added(task: "", label: "  ", startedAt: minutes(-30), endedAt: minutes(-15)),
      DaySection.added(task: "", label: "Later", startedAt: minutes(-5), endedAt: minutes(30)),
      DaySection.added(task: "", label: "Yesterday", startedAt: minutes(-240), endedAt: minutes(-200)),
      DaySection.added(task: "", label: "Backwards", startedAt: minutes(-15), endedAt: minutes(-30)),
    ]
    let before = Self.answered([Self.section("Phone", id: "p", at: 400)])
    var pass = before
    var queue = JournalSync()
    for section in cases {
      #expect(throws: DaemonError.self, "\(section.label) was saved") {
        try pass.save(section, now: kMorning, queue: &queue)
      }
    }
    #expect(queue.edits.isEmpty)
    #expect(pass == before)
  }
}
