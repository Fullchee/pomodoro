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
  internal func aSettingsChangeAppliesFromTheNextStart() throws {
    var timeline = Timeline()
    _ = try timeline.setIntention("Next", at: instant(minutes: 0))
    var changed = Rules()
    changed.warningMinutes = 7
    _ = try timeline.start(kTwoSections, at: instant(minutes: 0), rules: changed)
    #expect(timeline.phase(at: instant(minutes: 14)) == .warning)
  }

  @Test
  internal func sectionRunningOutStartsAMissedBreak() throws {
    var timeline = try startedTimeline()
    let events = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    #expect(
      events == [
        .sectionEnded(label: "Draft", outcome: .missed, breakMinutes: 5, at: instant(minutes: 20)),
        .breakStarted(length: .seconds(300), at: instant(minutes: 20)),
      ])
  }

  @Test
  internal func nothingHappensBeforeTheDeadline() throws {
    var timeline = try startedTimeline()
    #expect(timeline.catchUp(MacReading(now: instant(minutes: 19.9))).isEmpty)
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
    #expect(events.first == .sectionEnded(label: "Draft", outcome: .done, breakMinutes: 5, at: instant(minutes: 12)))
  }

  @Test
  internal func doneOutsideASectionIsRefused() {
    var timeline = Timeline()
    #expect(throws: TimelineError.notWorking) { try timeline.finishSection(at: instant(minutes: 0)) }
  }

  @Test
  internal func breakEndingStartsTheNextSection() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 21))
    let events = timeline.catchUp(MacReading(now: instant(minutes: 25)))
    #expect(
      events == [
        .breakEnded(at: instant(minutes: 25)),
        .sectionStarted(label: "Edit", length: SectionLength(minutes: 40, breakMinutes: 10), at: instant(minutes: 25)),
      ])
  }

  @Test
  internal func longSectionGetsATenMinuteBreakThenIdle() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 21))
    _ = timeline.catchUp(MacReading(now: instant(minutes: 65)))
    _ = try timeline.setIntention("Rest", at: instant(minutes: 66))
    #expect(timeline.catchUp(MacReading(now: instant(minutes: 74))).isEmpty)
    let events = timeline.catchUp(MacReading(now: instant(minutes: 75)))
    #expect(events.last == .breakEnded(at: instant(minutes: 75)))
    #expect(timeline.state == .idle)
  }

  @Test
  internal func catchesUpEveryDeadlineInOneReading() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 21))
    _ = timeline.catchUp(MacReading(now: instant(minutes: 200)))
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
    _ = timeline.catchUp(MacReading(now: instant(minutes: 21)))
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
    let events = timeline.catchUp(MacReading(now: instant(minutes: 10), slept: .seconds(5 * 60)))
    #expect(events == [.sectionEnded(label: "Draft", outcome: .rested, breakMinutes: nil, at: instant(minutes: 5))])
    #expect(timeline.state == .idle)
  }

  @Test
  internal func shortSleepKeepsTheSectionRunning() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 9), slept: .seconds(4 * 60)))
    #expect(timeline.remaining(at: instant(minutes: 9)) == .seconds(11 * 60))
  }

  @Test
  internal func sleepDuringABreakCountsAsBreakTime() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 20))
    _ = timeline.catchUp(MacReading(now: instant(minutes: 26), slept: .seconds(5 * 60)))
    #expect(timeline.phase(at: instant(minutes: 26)) == .working)
  }

  @Test
  internal func breakEndingInSleepStartsTheNextSectionOnWake() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 20))
    let events = timeline.catchUp(MacReading(now: instant(minutes: 50), slept: .seconds(29 * 60)))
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
    _ = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    #expect(timeline.catchUp(MacReading(now: instant(minutes: 50), slept: .seconds(29 * 60))).isEmpty)
    #expect(timeline.phase(at: instant(minutes: 50)) == .onBreak)
    let events = try timeline.setIntention("Edit", at: instant(minutes: 51))
    let length = SectionLength(minutes: kEditMinutes, breakMinutes: 10)
    #expect(events.last == .sectionStarted(label: "Edit", length: length, at: instant(minutes: 51)))
  }

  @Test
  internal func breakOutlastingSleepKeepsRunningOnWake() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 20)))
    let events = timeline.catchUp(MacReading(now: instant(minutes: 23), slept: .seconds(2 * 60)))
    #expect(events.isEmpty)
    #expect(timeline.phase(at: instant(minutes: 23)) == .onBreak)
  }

  @Test
  internal func sleepWithTheFakeClockReplaysAWholeBreak() throws {
    let clock = FakeClock()
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Code", minutes: 10), at: clock.now)
    clock.advance(by: .seconds(10 * 60))
    _ = timeline.catchUp(MacReading(now: clock.now))
    _ = try timeline.setIntention("Next", at: clock.now)
    clock.advance(by: .seconds(3_600))
    _ = timeline.catchUp(MacReading(now: clock.now, slept: .seconds(3_600)))
    #expect(timeline.state == .idle)
  }

  @Test
  internal func anEventMovesTheEndUpSoItsBreakEndsBeforeIt() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 1), nextEventAt: instant(minutes: 25)))
    #expect(timeline.remaining(at: instant(minutes: 1)) == .seconds(14 * 60))
  }

  @Test
  internal func anEventLeavesRoomForALongerBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 45), at: instant(minutes: 0))
    // The shortest break would let work run to 40 minutes, but that much work earns a longer one.
    _ = timeline.catchUp(MacReading(now: instant(minutes: 1), nextEventAt: instant(minutes: 50)))
    let events = timeline.catchUp(MacReading(now: instant(minutes: 35)))
    #expect(events.last == .breakStarted(length: .seconds(10 * 60), at: instant(minutes: 35)))
  }

  @Test
  internal func anEventNeverAddsTime() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 1), nextEventAt: instant(minutes: 40)))
    #expect(timeline.remaining(at: instant(minutes: 0)) == .seconds(kDraftMinutes * 60))
  }

  @Test
  internal func anEventKeepsTheShortestSection() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 1), nextEventAt: instant(minutes: 13)))
    #expect(timeline.remaining(at: instant(minutes: 0)) == .seconds(Rules.sectionMinutes.lowerBound * 60))
  }

  @Test
  internal func anEventNeverEndsTheSectionInThePast() throws {
    var timeline = try startedTimeline()
    _ = timeline.catchUp(MacReading(now: instant(minutes: 12), nextEventAt: instant(minutes: 21)))
    #expect(timeline.remaining(at: instant(minutes: 12)) == .zero)
    let events = timeline.catchUp(MacReading(now: instant(minutes: 12)))
    #expect(events.contains(.breakStarted(length: Rules.breakLength, at: instant(minutes: 12))))
  }
}
