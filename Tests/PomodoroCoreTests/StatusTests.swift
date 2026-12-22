import Foundation
import PomodoroCore
import Testing

private let kNanosecondsPerMinute: Int64 = 60_000_000_000

private let kDraftMinutes = 20

private let kEditMinutes = 40

private func minutes(_ value: Int) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(value) * kNanosecondsPerMinute)
}

private let kPlan = Plan(
  task: "Spec",
  sections: [
    PlannedSection(label: "Draft", minutes: kDraftMinutes), PlannedSection(label: "Edit", minutes: kEditMinutes),
  ]
)

internal struct StatusTests {
  @Test
  internal func idleHasNoSection() {
    let status = Status(Timeline(), at: minutes(0))
    #expect(status.phase == .idle)
    #expect(status.section == nil)
    #expect(status.remainingSeconds == nil)
  }

  @Test
  internal func workingNamesTheSectionAndItsBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(kPlan, at: minutes(0))
    let status = Status(timeline, at: minutes(5))
    #expect(status.phase == .working)
    #expect(status.remainingSeconds == 15 * 60)
    #expect(status.section?.label == "Draft")
    #expect(status.section?.task == "Spec")
    #expect(status.section?.number == 1)
    #expect(status.section?.count == 2)
    #expect(status.section?.minutes == 20)
    #expect(status.section?.breakMinutes == 5)
    #expect(status.section?.outcome == nil)
  }

  @Test
  internal func breakCarriesTheOutcome() throws {
    var timeline = Timeline()
    _ = try timeline.start(kPlan, at: minutes(0))
    _ = timeline.catchUp(MacReading(now: minutes(20)))
    _ = timeline.catchUp(MacReading(now: minutes(20)))
    let status = Status(timeline, at: minutes(21))
    #expect(status.phase == .onBreak)
    #expect(status.section?.outcome == .missed)
    #expect(status.section?.breakMinutes == 5)
    #expect(status.remainingSeconds == 4 * 60)
  }

  @Test
  internal func remainingCountsDownLocallyAndStopsAtZero() throws {
    var timeline = Timeline()
    _ = try timeline.start(kPlan, at: minutes(0))
    let status = Status(timeline, at: minutes(0))
    #expect(status.remaining(after: .seconds(60)) == .seconds(19 * 60))
    #expect(status.remaining(after: .seconds(9_999)) == .zero)
    #expect(Status(Timeline(), at: minutes(0)).remaining(after: .zero) == nil)
  }

  @Test
  internal func breakPhaseEncodesAsBreak() throws {
    let json = try #require(String(bytes: try JSONEncoder().encode(Phase.onBreak), encoding: .utf8))
    #expect(json == "\"break\"")
  }

  @Test
  internal func callHoldShowsTimeToTheCap() throws {
    var timeline = Timeline()
    _ = try timeline.start(kPlan, at: minutes(0))
    _ = timeline.catchUp(MacReading(now: minutes(20), inCall: true))
    let status = Status(timeline, at: minutes(25))
    #expect(status.phase == .callHold)
    #expect(status.remainingSeconds == 25 * 60)
    #expect(status.section?.label == "Draft")
    #expect(status.canStartPlan == false)
  }

  @Test
  internal func theNextBreakShowsFiveMinutes() throws {
    var timeline = Timeline()
    _ = try timeline.start(kPlan, at: minutes(0))
    #expect(Status(timeline, at: minutes(0)).section?.breakMinutes == 5)
  }

  @Test
  internal func workingNamesTheBreakItsLengthEarns() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 45), at: minutes(0))
    #expect(Status(timeline, at: minutes(0)).section?.breakMinutes == 10)
    _ = try timeline.extend(at: minutes(5))
    #expect(Status(timeline, at: minutes(5)).section?.breakMinutes == 15)
  }

  @Test
  internal func aCallHoldCountsTheHeldMinutesTowardTheBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(kPlan, at: minutes(0))
    _ = timeline.catchUp(MacReading(now: minutes(20), inCall: true))
    #expect(Status(timeline, at: minutes(30)).section?.breakMinutes == 10)
  }

  @Test(arguments: [
    DaemonError.notIdle, .notWorking, .invalidPlan(.noSections), .invalidSetting(.unknown("x")), .passwordNotSet,
    .wrongPassword, .emptyPassword, .onBreak, .noExtensionsLeft, .outsideWorkHours(startHour: 9, endHour: 17),
    .invalidAlertURL("x"), .badRequest("x"), .unreachable("x"),
    .invalidJournal("x"), .checkInNotDue, .invalidScore(9), .emptyIntention, .reviewNotDue,
  ])
  internal func everyErrorExplainsItself(error: DaemonError) {
    #expect(!error.description.isEmpty)
  }

  @Test
  internal func planErrorsNameTheRule() {
    #expect(DaemonError.invalidPlan(.sectionTooLong(index: 1, minutes: 50)).description.contains("10-45 min"))
  }
}
