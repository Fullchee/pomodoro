import PomodoroCore
import Testing

private func at(_ minutes: Double) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(minutes * 60 * 1_000_000_000))
}

private func working(minutes: Int = 20, autoStarted: Bool = false) throws -> Timeline {
  var timeline = Timeline()
  _ = try timeline.start(.single(minutes: minutes, label: "Code"), autoStarted: autoStarted, at: at(0))
  return timeline
}

private func breakOf(_ timeline: Timeline) -> ActiveBreak? {
  if case .onBreak(let rest) = timeline.state { rest } else { nil }
}

struct CallHoldTests {
  @Test func sectionEndingInACallWaits() throws {
    var timeline = try working()
    let events = timeline.advance(to: at(20), inCall: true)
    #expect(events == [.callHoldStarted(label: "Code", at: at(20))])
    #expect(timeline.phase(at: at(21)) == .callHold)
    #expect(timeline.remaining(at: at(21)) == .seconds(29 * 60))
  }

  @Test func callEndingStartsAMissedBreakThen() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(20), inCall: true)
    #expect(timeline.advance(to: at(25), inCall: true).isEmpty)
    let events = timeline.advance(to: at(32), inCall: false)
    #expect(
      events == [
        .callHoldEnded(capReached: false, at: at(32)), .sectionEnded(label: "Code", outcome: .missed, at: at(32)),
        .breakStarted(length: .seconds(300), at: at(32)),
      ])
  }

  @Test func capReachedLocksAnyway() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(20), inCall: true)
    let events = timeline.advance(to: at(53), inCall: true)
    #expect(events.first == .callHoldEnded(capReached: true, at: at(50)))
    #expect(breakOf(timeline)?.startedAt == at(50))
  }

  @Test func catchUpPastTheCapInOneStep() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(52), inCall: true)
    #expect(breakOf(timeline)?.startedAt == at(50))
  }

  @Test func doneInAHoldStartsTheBreakAsMissed() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(20), inCall: true)
    let events = try timeline.finishSection(at: at(22))
    #expect(events.first == .callHoldEnded(capReached: false, at: at(22)))
    #expect(breakOf(timeline)?.outcome == .missed)
  }

  @Test func sleepEndsTheHoldAndCountsAsBreak() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(20), inCall: true)
    _ = timeline.systemSlept(from: at(21), to: at(40))
    #expect(timeline.state == .idle)
  }

  @Test func noPlanCanStartInAHold() throws {
    var timeline = try working(autoStarted: true)
    _ = timeline.advance(to: at(20), inCall: true)
    #expect(!timeline.canStartPlan(at: at(20)))
    #expect(throws: TimelineError.notIdle) { try timeline.start(.single(), at: at(20)) }
  }

  @Test func menuShowsTheHold() {
    #expect(Display.menuTitle(phase: .callHold, remaining: .seconds(90)) == "Call 1:30")
  }
}

struct IdleTests {
  @Test func idleAsLongAsTheBreakRestsTheSection() throws {
    var timeline = try working()
    let events = timeline.idle(since: at(3), at: at(8))
    #expect(events == [.sectionEnded(label: "Code", outcome: .rested, at: at(3))])
    #expect(timeline.state == .idle)
  }

  @Test func shorterIdleKeepsWorking() throws {
    var timeline = try working()
    #expect(timeline.idle(since: at(3), at: at(7)).isEmpty)
  }

  @Test func onlyIdleInsideTheSectionCounts() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 20), at: at(10))
    #expect(timeline.idle(since: at(0), at: at(14)).isEmpty)
    #expect(timeline.idle(since: at(0), at: at(15)) == [.sectionEnded(label: Plan.untitled, outcome: .rested, at: at(10))])
  }

  @Test func idleOutsideASectionDoesNothing() {
    var timeline = Timeline()
    #expect(timeline.idle(since: at(0), at: at(60)).isEmpty)
  }
}

struct TakeoverTests {
  @Test func aPlanReplacesAFreshAutoStartFromItsStart() throws {
    var timeline = try working(minutes: 25, autoStarted: true)
    let events = try timeline.start(.single(minutes: 40, label: "Plan"), at: at(3))
    #expect(
      events == [
        .autoStartReplaced(label: "Code", at: at(3)), .sectionStarted(label: "Plan", minutes: 40, at: at(0)),
      ])
    #expect(timeline.remaining(at: at(3)) == .seconds(37 * 60))
  }

  @Test func theWindowCloses() throws {
    var timeline = try working(autoStarted: true)
    #expect(timeline.canStartPlan(at: at(4.9)))
    #expect(!timeline.canStartPlan(at: at(5)))
    #expect(throws: TimelineError.notIdle) { try timeline.start(.single(), at: at(5)) }
  }

  @Test func aManualSectionIsNeverReplaced() throws {
    var timeline = try working()
    #expect(!timeline.canStartPlan(at: at(1)))
    #expect(throws: TimelineError.notIdle) { try timeline.start(.single(), at: at(1)) }
  }

  @Test func aBadPlanLeavesTheAutoStartRunning() throws {
    var timeline = try working(autoStarted: true)
    let before = timeline
    #expect(throws: TimelineError.invalidPlan(.noSections)) {
      try timeline.start(Plan(task: "x", sections: []), at: at(1))
    }
    #expect(timeline == before)
  }

  @Test func idleAndBreakStates() throws {
    #expect(Timeline().canStartPlan(at: at(0)))
    var timeline = try working()
    _ = try timeline.finishSection(at: at(1))
    #expect(!timeline.canStartPlan(at: at(1)))
  }
}

struct PenaltyTests {
  @Test func eachTamperAddsUpToTheCap() {
    var timeline = Timeline()
    timeline.addTamperPenalty()
    #expect(timeline.penaltyMinutes == 5)
    for _ in 1...10 { timeline.addTamperPenalty() }
    #expect(timeline.penaltyMinutes == 30)
  }

  @Test func theNextBreakTakesThePenalty() throws {
    var timeline = try working()
    timeline.addTamperPenalty()
    #expect(timeline.breakLength(afterSectionMinutes: 20) == .seconds(10 * 60))
    _ = try timeline.finishSection(at: at(5))
    #expect(breakOf(timeline)?.endsAt == at(15))
    #expect(timeline.penalty == .zero)
  }

  @Test func restingNeedsThePenaltyTooAndServesIt() throws {
    var timeline = try working()
    timeline.addTamperPenalty()
    #expect(timeline.idle(since: at(1), at: at(6)).isEmpty)
    #expect(!timeline.idle(since: at(1), at: at(11)).isEmpty)
    #expect(timeline.penalty == .zero)
  }

  @Test func aPenaltyCarriesIntoANewTimeline() {
    #expect(Timeline(penalty: .seconds(600)).penaltyMinutes == 10)
  }
}

struct CallReadingTests {
  @Test(arguments: [
    (CallReading(micInUse: false, cameraInUse: true, micApps: []), true),
    (CallReading(micInUse: false, cameraInUse: false, micApps: ["us.zoom.xos"]), false),
    (CallReading(micInUse: true, cameraInUse: false, micApps: nil), true),
    (CallReading(micInUse: true, cameraInUse: false, micApps: ["com.kitlangton.Hex"]), false),
    (CallReading(micInUse: true, cameraInUse: false, micApps: ["com.electron.wispr-flow", "us.zoom.xos"]), true),
    (CallReading(micInUse: true, cameraInUse: false, micApps: []), false),
  ])
  func decidesACall(reading: CallReading, isCall: Bool) {
    #expect(reading.isCall == isCall)
  }

  @Test func activeMeansInputInTheLastMinute() {
    #expect(Activity(idleSeconds: 59, call: .none).isActive)
    #expect(!Activity(idleSeconds: 60, call: .none).isActive)
  }

  /// Reads the real devices once; only checks the probes run and return sane values.
  @Test func systemProbesRead() {
    let activity = SystemActivity.read()
    #expect(activity.idleSeconds >= 0)
    if let apps = activity.call.micApps { #expect(apps.allSatisfy { !$0.isEmpty }) }
  }
}
