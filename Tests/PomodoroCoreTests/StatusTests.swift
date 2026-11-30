import Foundation
import PomodoroCore
import Testing

private func minutes(_ value: Int) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(value) * 60_000_000_000)
}

private let plan = Plan(
  task: "Spec", sections: [PlannedSection(label: "Draft", minutes: 20), PlannedSection(label: "Edit", minutes: 40)])

struct StatusTests {
  @Test func idleHasNoSection() {
    let status = Status(Timeline(), at: minutes(0))
    #expect(status.phase == .idle)
    #expect(status.section == nil)
    #expect(status.remainingSeconds == nil)
  }

  @Test func workingNamesTheSectionAndItsBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(plan, at: minutes(0))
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

  @Test func breakCarriesTheOutcome() throws {
    var timeline = Timeline()
    _ = try timeline.start(plan, at: minutes(0))
    _ = timeline.advance(to: minutes(20))
    _ = timeline.advance(to: minutes(20))
    let status = Status(timeline, at: minutes(21))
    #expect(status.phase == .onBreak)
    #expect(status.section?.outcome == .missed)
    #expect(status.section?.breakMinutes == 5)
    #expect(status.remainingSeconds == 4 * 60)
  }

  @Test func remainingCountsDownLocallyAndStopsAtZero() throws {
    var timeline = Timeline()
    _ = try timeline.start(plan, at: minutes(0))
    let status = Status(timeline, at: minutes(0))
    #expect(status.remaining(after: .seconds(60)) == .seconds(19 * 60))
    #expect(status.remaining(after: .seconds(9_999)) == .zero)
    #expect(Status(Timeline(), at: minutes(0)).remaining(after: .zero) == nil)
  }

  @Test func breakPhaseEncodesAsBreak() throws {
    let json = String(decoding: try JSONEncoder().encode(Phase.onBreak), as: UTF8.self)
    #expect(json == "\"break\"")
  }

  @Test func callHoldShowsTimeToTheCap() throws {
    var timeline = Timeline()
    _ = try timeline.start(plan, at: minutes(0))
    _ = timeline.advance(to: minutes(20), inCall: true)
    let status = Status(timeline, at: minutes(25))
    #expect(status.phase == .callHold)
    #expect(status.remainingSeconds == 25 * 60)
    #expect(status.section?.label == "Draft")
    #expect(status.canStartPlan == false)
  }

  @Test func penaltyShowsInTheNextBreak() throws {
    var timeline = Timeline()
    timeline.addTamperPenalty()
    #expect(Status(timeline, at: minutes(0)).penaltyMinutes == 5)
    _ = try timeline.start(plan, at: minutes(0))
    #expect(Status(timeline, at: minutes(0)).section?.breakMinutes == 10)
  }

  @Test(arguments: [
    DaemonError.notIdle, .notWorking, .invalidPlan(.noSections), .invalidSetting(.unknown("x")), .passwordNotSet,
    .wrongPassword, .emptyPassword, .onBreak, .invalidAlertURL("x"), .badRequest("x"), .unreachable("x"),
    .invalidJournal("x"), .checkInNotDue, .invalidScore(9),
  ])
  func everyErrorExplainsItself(error: DaemonError) {
    #expect(!error.description.isEmpty)
  }

  @Test func planErrorsNameTheRule() {
    #expect(DaemonError.invalidPlan(.sectionTooLong(index: 1, minutes: 50)).description.contains("10-45 min"))
  }
}
