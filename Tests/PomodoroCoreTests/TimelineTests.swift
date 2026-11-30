import PomodoroCore
import Testing

private let twoSections = Plan(
  task: "Spec", sections: [PlannedSection(label: "Draft", minutes: 20), PlannedSection(label: "Edit", minutes: 40)])

private func instant(minutes: Double) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(minutes * 60 * 1_000_000_000))
}

private func started(_ plan: Plan = twoSections) throws -> Timeline {
  var timeline = Timeline()
  _ = try timeline.start(plan, at: instant(minutes: 0))
  return timeline
}

struct TimelineTests {
  @Test func startsTheFirstSection() throws {
    var timeline = Timeline()
    let events = try timeline.start(twoSections, at: instant(minutes: 0))
    #expect(events == [.sectionStarted(label: "Draft", minutes: 20, at: instant(minutes: 0))])
  }

  @Test func refusesAStartWhileWorking() throws {
    var timeline = try started()
    #expect(throws: TimelineError.notIdle) { try timeline.start(twoSections, at: instant(minutes: 1)) }
  }

  @Test func refusesAnInvalidPlan() {
    var timeline = Timeline()
    #expect(throws: TimelineError.invalidPlan(.sectionTooLong(index: 0, minutes: 50))) {
      try timeline.start(.single(minutes: 50), at: instant(minutes: 0))
    }
  }

  @Test func sectionRunningOutStartsAMissedBreak() throws {
    var timeline = try started()
    let events = timeline.advance(to: instant(minutes: 20))
    #expect(
      events == [
        .sectionEnded(label: "Draft", outcome: .missed, at: instant(minutes: 20)),
        .breakStarted(length: .seconds(300), at: instant(minutes: 20)),
      ])
  }

  @Test func nothingHappensBeforeTheDeadline() throws {
    var timeline = try started()
    #expect(timeline.advance(to: instant(minutes: 19.9)).isEmpty)
  }

  @Test func doneStartsTheBreakEarly() throws {
    var timeline = try started()
    _ = try timeline.finishSection(at: instant(minutes: 12))
    #expect(timeline.remaining(at: instant(minutes: 12)) == .seconds(300))
  }

  @Test func doneMarksTheSectionDone() throws {
    var timeline = try started()
    let events = try timeline.finishSection(at: instant(minutes: 12))
    #expect(events.first == .sectionEnded(label: "Draft", outcome: .done, at: instant(minutes: 12)))
  }

  @Test func doneOutsideASectionIsRefused() {
    var timeline = Timeline()
    #expect(throws: TimelineError.notWorking) { try timeline.finishSection(at: instant(minutes: 0)) }
  }

  @Test func breakEndingStartsTheNextSection() throws {
    var timeline = try started()
    _ = timeline.advance(to: instant(minutes: 20))
    let events = timeline.advance(to: instant(minutes: 25))
    #expect(
      events == [
        .breakEnded(at: instant(minutes: 25)),
        .sectionStarted(label: "Edit", minutes: 40, at: instant(minutes: 25)),
      ])
  }

  @Test func longSectionGetsATenMinuteBreakThenIdle() throws {
    var timeline = try started()
    _ = timeline.advance(to: instant(minutes: 65))
    let events = timeline.advance(to: instant(minutes: 75))
    #expect(events.last == .breakEnded(at: instant(minutes: 75)))
    #expect(timeline.state == .idle)
  }

  @Test func catchesUpEveryDeadlineInOneAdvance() throws {
    var timeline = try started()
    _ = timeline.advance(to: instant(minutes: 200))
    #expect(timeline.state == .idle)
  }

  @Test(arguments: [(0.0, Phase.working), (14.9, .working), (15.0, .warning), (19.0, .warning)])
  func phaseTurnsToWarningFiveMinutesBeforeTheLock(minutes: Double, phase: Phase) throws {
    let timeline = try started()
    #expect(timeline.phase(at: instant(minutes: minutes)) == phase)
  }

  @Test func phaseIsBreakDuringABreak() throws {
    var timeline = try started()
    _ = timeline.advance(to: instant(minutes: 21))
    #expect(timeline.phase(at: instant(minutes: 21)) == .onBreak)
  }

  @Test func idleHasNoRemainingTimeOrPhase() {
    let timeline = Timeline()
    #expect(timeline.remaining(at: instant(minutes: 0)) == nil)
    #expect(timeline.phase(at: instant(minutes: 0)) == .idle)
  }

  @Test func remainingNeverGoesNegative() throws {
    let timeline = try started()
    #expect(timeline.remaining(at: instant(minutes: 30)) == .zero)
  }

  @Test func sleepAsLongAsTheBreakEndsTheSectionAsRested() throws {
    var timeline = try started()
    let events = timeline.systemSlept(from: instant(minutes: 5), to: instant(minutes: 10))
    #expect(events == [.sectionEnded(label: "Draft", outcome: .rested, at: instant(minutes: 5))])
    #expect(timeline.state == .idle)
  }

  @Test func shortSleepKeepsTheSectionRunning() throws {
    var timeline = try started()
    _ = timeline.systemSlept(from: instant(minutes: 5), to: instant(minutes: 9))
    #expect(timeline.remaining(at: instant(minutes: 9)) == .seconds(11 * 60))
  }

  @Test func sleepDuringABreakCountsAsBreakTime() throws {
    var timeline = try started()
    _ = timeline.advance(to: instant(minutes: 20))
    _ = timeline.systemSlept(from: instant(minutes: 21), to: instant(minutes: 26))
    #expect(timeline.phase(at: instant(minutes: 26)) == .working)
  }

  @Test func sleepWithTheFakeClockReplaysAWholeBreak() throws {
    let clock = FakeClock()
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 10), at: clock.now)
    clock.advance(by: .seconds(10 * 60))
    _ = timeline.advance(to: clock.now)
    let asleep = clock.now
    clock.advance(by: .seconds(3600))
    _ = timeline.systemSlept(from: asleep, to: clock.now)
    #expect(timeline.state == .idle)
  }
}
