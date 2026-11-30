import PomodoroCore
import Testing

internal struct CallHoldTests {
  @Test
  internal func sectionEndingInACallWaits() throws {
    var timeline = try working()
    let events = timeline.advance(to: at(20), inCall: true)
    #expect(events == [.callHoldStarted(label: "Code", at: at(20))])
    #expect(timeline.phase(at: at(21)) == .callHold)
    #expect(timeline.remaining(at: at(21)) == .seconds(29 * 60))
  }

  @Test
  internal func callEndingStartsAMissedBreakThen() throws {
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

  @Test
  internal func capReachedLocksAnyway() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(20), inCall: true)
    let events = timeline.advance(to: at(53), inCall: true)
    #expect(events.first == .callHoldEnded(capReached: true, at: at(50)))
    #expect(breakOf(timeline)?.startedAt == at(50))
  }

  @Test
  internal func catchUpPastTheCapInOneStep() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(52), inCall: true)
    #expect(breakOf(timeline)?.startedAt == at(50))
  }

  @Test
  internal func doneInAHoldStartsTheBreakAsMissed() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(20), inCall: true)
    let events = try timeline.finishSection(at: at(22))
    #expect(events.first == .callHoldEnded(capReached: false, at: at(22)))
    #expect(breakOf(timeline)?.outcome == .missed)
  }

  @Test
  internal func sleepEndsTheHoldAndCountsAsBreak() throws {
    var timeline = try working()
    _ = timeline.advance(to: at(20), inCall: true)
    _ = timeline.systemSlept(from: at(21), to: at(40))
    #expect(timeline.state == .idle)
  }

  @Test
  internal func noPlanCanStartInAHold() throws {
    var timeline = try working(minutes: 20, autoStarted: true)
    _ = timeline.advance(to: at(20), inCall: true)
    #expect(!timeline.canStartPlan(at: at(20)))
    #expect(throws: TimelineError.notIdle) { try timeline.start(.single(), at: at(20)) }
  }

  @Test
  internal func menuShowsTheHold() {
    #expect(Display.menuTitle(phase: .callHold, remaining: .seconds(90)) == "Call 1:30")
  }
}
