import PomodoroCore
import Testing

internal struct CallHoldTests {
  @Test
  internal func sectionEndingInACallWaits() throws {
    var timeline = try working()
    let events = timeline.catchUp(MacReading(now: at(20), inCall: true))
    #expect(events == [.callHoldStarted(label: "Code", reason: .call, at: at(20))])
    #expect(timeline.phase(at: at(21)) == .callHold)
    #expect(timeline.remaining(at: at(21)) == .seconds(29 * 60))
  }

  @Test
  internal func callEndingStartsAMissedBreakThen() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    #expect(timeline.catchUp(MacReading(now: at(25), inCall: true)).isEmpty)
    let events = timeline.catchUp(MacReading(now: at(32), inCall: false))
    #expect(
      events == [
        .callHoldEnded(reason: .call, capReached: false, at: at(32)),
        .sectionEnded(label: "Code", outcome: .missed, breakMinutes: 10, at: at(32)),
        .breakStarted(length: .seconds(600), at: at(32)),
      ])
  }

  @Test
  internal func capReachedLocksAnyway() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    let events = timeline.catchUp(MacReading(now: at(53), inCall: true))
    #expect(events.first == .callHoldEnded(reason: .call, capReached: true, at: at(50)))
    #expect(breakOf(timeline)?.startedAt == at(50))
  }

  @Test
  internal func catchUpPastTheCapInOneStep() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(52), inCall: true))
    #expect(breakOf(timeline)?.startedAt == at(50))
  }

  @Test
  internal func doneInAHoldStartsTheBreakAsMissed() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    let events = try timeline.finishSection(at: at(22))
    #expect(events.first == .callHoldEnded(reason: .call, capReached: false, at: at(22)))
    #expect(breakOf(timeline)?.outcome == .missed)
  }

  @Test
  internal func sleepEndsTheHoldAndCountsAsBreak() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    _ = timeline.catchUp(MacReading(now: at(40), slept: .seconds(19 * 60)))
    _ = try timeline.setIntention("Next", at: at(40))
    #expect(timeline.state == .idle)
  }

  @Test
  internal func noPlanCanStartInAHold() throws {
    var timeline = try working(minutes: 20, autoStarted: true)
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    #expect(!timeline.canStartPlan(at: at(20)))
    #expect(throws: TimelineError.notIdle) { try timeline.start(.single(label: "Code"), at: at(20)) }
  }
}
