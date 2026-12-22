import PomodoroCore
import Testing

private let kDraftMinutes = 20

private let kEditMinutes = 40

private let kNanosecondsPerMinute = 60_000_000_000.0

private let kTwoSections = Plan(
  task: "Spec",
  sections: [
    PlannedSection(label: "Draft", minutes: kDraftMinutes), PlannedSection(label: "Edit", minutes: kEditMinutes),
  ]
)

private func instant(minutes: Double) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(minutes * kNanosecondsPerMinute))
}

private func startedTimeline(_ plan: Plan = kTwoSections) throws -> Timeline {
  var timeline = Timeline()
  _ = try timeline.start(plan, at: instant(minutes: 0))
  return timeline
}

internal struct TimelineTests {
  @Test
  internal func startsTheFirstSection() throws {
    var timeline = Timeline()
    let events = try timeline.start(kTwoSections, at: instant(minutes: 0))
    #expect(
      events == [
        .planStarted(task: "Spec", at: instant(minutes: 0)),
        .sectionStarted(label: "Draft", length: SectionLength(minutes: 20, breakMinutes: 5), at: instant(minutes: 0)),
      ])
  }

  @Test
  internal func anAutoStartSaysSo() throws {
    var timeline = Timeline()
    let events = try timeline.start(kTwoSections, at: instant(minutes: 0), autoStarted: true)
    let length = SectionLength(minutes: 20, breakMinutes: 5)
    #expect(
      events.last == .sectionStarted(label: "Draft", length: length, autoStarted: true, at: instant(minutes: 0)))
  }

  @Test
  internal func refusesAStartWhileWorking() throws {
    var timeline = try startedTimeline()
    #expect(throws: TimelineError.notIdle) { try timeline.start(kTwoSections, at: instant(minutes: 1)) }
  }

  @Test
  internal func refusesAnInvalidPlan() {
    var timeline = Timeline()
    #expect(throws: TimelineError.invalidPlan(.sectionTooLong(index: 0, minutes: 50))) {
      try timeline.start(.single(label: "Code", minutes: 50), at: instant(minutes: 0))
    }
  }

  @Test
  internal func sectionRunningOutStartsAMissedBreak() throws {
    var timeline = try startedTimeline()
    let events = timeline.advance(to: instant(minutes: 20))
    #expect(
      events == [
        .sectionEnded(label: "Draft", outcome: .missed, at: instant(minutes: 20)),
        .breakStarted(length: .seconds(300), at: instant(minutes: 20)),
      ])
  }

  @Test
  internal func nothingHappensBeforeTheDeadline() throws {
    var timeline = try startedTimeline()
    #expect(timeline.advance(to: instant(minutes: 19.9)).isEmpty)
  }

  @Test
  internal func doneStartsTheBreakEarly() throws {
    var timeline = try startedTimeline()
    _ = try timeline.finishSection(at: instant(minutes: 12))
    #expect(timeline.remaining(at: instant(minutes: 12)) == .seconds(300))
  }

  @Test
  internal func doneMarksTheSectionDone() throws {
    var timeline = try startedTimeline()
    let events = try timeline.finishSection(at: instant(minutes: 12))
    #expect(events.first == .sectionEnded(label: "Draft", outcome: .done, at: instant(minutes: 12)))
  }

  @Test
  internal func doneOutsideASectionIsRefused() {
    var timeline = Timeline()
    #expect(throws: TimelineError.notWorking) { try timeline.finishSection(at: instant(minutes: 0)) }
  }

  @Test
  internal func breakEndingStartsTheNextSection() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 20))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 21))
    let events = timeline.advance(to: instant(minutes: 25))
    #expect(
      events == [
        .breakEnded(at: instant(minutes: 25)),
        .sectionStarted(label: "Edit", length: SectionLength(minutes: 40, breakMinutes: 10), at: instant(minutes: 25)),
      ])
  }

  @Test
  internal func longSectionGetsATenMinuteBreakThenIdle() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 20))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 21))
    _ = timeline.advance(to: instant(minutes: 65))
    _ = try timeline.setIntention("Rest", at: instant(minutes: 66))
    #expect(timeline.advance(to: instant(minutes: 74)).isEmpty)
    let events = timeline.advance(to: instant(minutes: 75))
    #expect(events.last == .breakEnded(at: instant(minutes: 75)))
    #expect(timeline.state == .idle)
  }

  @Test
  internal func catchesUpEveryDeadlineInOneAdvance() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 20))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 21))
    _ = timeline.advance(to: instant(minutes: 200))
    #expect(timeline.phase(at: instant(minutes: 200)) == .onBreak)
    #expect(timeline.remaining(at: instant(minutes: 200)) == .zero)
  }

  @Test(arguments: [(0.0, Phase.working), (14.9, .working), (15.0, .warning), (19.0, .warning)])
  internal func phaseTurnsToWarningFiveMinutesBeforeTheLock(minutes: Double, phase: Phase) throws {
    let timeline = try startedTimeline()
    #expect(timeline.phase(at: instant(minutes: minutes)) == phase)
  }

  @Test
  internal func phaseIsBreakDuringABreak() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 21))
    #expect(timeline.phase(at: instant(minutes: 21)) == .onBreak)
  }

  @Test
  internal func idleHasNoRemainingTimeOrPhase() {
    let timeline = Timeline()
    #expect(timeline.remaining(at: instant(minutes: 0)) == nil)
    #expect(timeline.phase(at: instant(minutes: 0)) == .idle)
  }

  @Test
  internal func remainingNeverGoesNegative() throws {
    let timeline = try startedTimeline()
    #expect(timeline.remaining(at: instant(minutes: 30)) == .zero)
  }

  @Test
  internal func sleepAsLongAsTheBreakEndsTheSectionAsRested() throws {
    var timeline = try startedTimeline()
    let events = timeline.systemSlept(from: instant(minutes: 5), to: instant(minutes: 10))
    #expect(events == [.sectionEnded(label: "Draft", outcome: .rested, at: instant(minutes: 5))])
    #expect(timeline.state == .idle)
  }

  @Test
  internal func shortSleepKeepsTheSectionRunning() throws {
    var timeline = try startedTimeline()
    _ = timeline.systemSlept(from: instant(minutes: 5), to: instant(minutes: 9))
    #expect(timeline.remaining(at: instant(minutes: 9)) == .seconds(11 * 60))
  }

  @Test
  internal func sleepDuringABreakCountsAsBreakTime() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 20))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 20))
    _ = timeline.systemSlept(from: instant(minutes: 21), to: instant(minutes: 26))
    #expect(timeline.phase(at: instant(minutes: 26)) == .working)
  }

  @Test
  internal func breakEndingInSleepStartsTheNextSectionOnWake() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 20))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 20))
    let events = timeline.systemSlept(from: instant(minutes: 21), to: instant(minutes: 50))
    let length = SectionLength(minutes: kEditMinutes, breakMinutes: 10)
    #expect(
      events == [
        .breakEnded(at: instant(minutes: 25)),
        .sectionStarted(label: "Edit", length: length, at: instant(minutes: 50)),
      ]
    )
    #expect(timeline.remaining(at: instant(minutes: 50)) == .seconds(Int64(kEditMinutes * 60)))
  }

  @Test
  internal func breakEndingInSleepWithNoIntentionHoldsTheLockOnWake() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 20))
    #expect(timeline.systemSlept(from: instant(minutes: 21), to: instant(minutes: 50)).isEmpty)
    #expect(timeline.phase(at: instant(minutes: 50)) == .onBreak)
    let events = try timeline.setIntention("Edit", at: instant(minutes: 51))
    let length = SectionLength(minutes: kEditMinutes, breakMinutes: 10)
    #expect(events.last == .sectionStarted(label: "Edit", length: length, at: instant(minutes: 51)))
  }

  @Test
  internal func breakOutlastingSleepKeepsRunningOnWake() throws {
    var timeline = try startedTimeline()
    _ = timeline.advance(to: instant(minutes: 20))
    let events = timeline.systemSlept(from: instant(minutes: 21), to: instant(minutes: 23))
    #expect(events.isEmpty)
    #expect(timeline.phase(at: instant(minutes: 23)) == .onBreak)
  }

  @Test
  internal func sleepWithTheFakeClockReplaysAWholeBreak() throws {
    let clock = FakeClock()
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Code", minutes: 10), at: clock.now)
    clock.advance(by: .seconds(10 * 60))
    _ = timeline.advance(to: clock.now)
    _ = try timeline.setIntention("Next", at: clock.now)
    let asleep = clock.now
    clock.advance(by: .seconds(3_600))
    _ = timeline.systemSlept(from: asleep, to: clock.now)
    #expect(timeline.state == .idle)
  }

  @Test
  internal func endSectionMovesTheEndUpToTheDeadline() throws {
    var timeline = try startedTimeline()
    timeline.endSection(by: instant(minutes: 15), at: instant(minutes: 1))
    #expect(timeline.remaining(at: instant(minutes: 1)) == .seconds(14 * 60))
  }

  @Test
  internal func endSectionLeavesRoomForALongerBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 45), at: instant(minutes: 0))
    // The daemon's deadline leaves room for the shortest break; 40 minutes of work earns a longer one.
    timeline.endSection(by: instant(minutes: 40), at: instant(minutes: 1))
    let events = timeline.advance(to: instant(minutes: 35))
    #expect(events.last == .breakStarted(length: .seconds(10 * 60), at: instant(minutes: 35)))
  }

  @Test
  internal func endSectionNeverAddsTime() throws {
    var timeline = try startedTimeline()
    timeline.endSection(by: instant(minutes: 30), at: instant(minutes: 1))
    #expect(timeline.remaining(at: instant(minutes: 0)) == .seconds(kDraftMinutes * 60))
  }

  @Test
  internal func endSectionKeepsTheShortestSection() throws {
    var timeline = try startedTimeline()
    timeline.endSection(by: instant(minutes: 3), at: instant(minutes: 1))
    #expect(timeline.remaining(at: instant(minutes: 0)) == .seconds(Rules.sectionMinutes.lowerBound * 60))
  }

  @Test
  internal func endSectionNeverEndsInThePast() throws {
    var timeline = try startedTimeline()
    timeline.endSection(by: instant(minutes: 11), at: instant(minutes: 12))
    #expect(timeline.remaining(at: instant(minutes: 12)) == .zero)
    let events = timeline.advance(to: instant(minutes: 12))
    #expect(events.contains(.breakStarted(length: Rules.breakLength, at: instant(minutes: 12))))
  }
}
