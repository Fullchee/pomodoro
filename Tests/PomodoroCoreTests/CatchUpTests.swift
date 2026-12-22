import PomodoroCore
import Testing

/// Combinations of sleep, calls, Held meetings, calendar events and idle in one Mac reading.
@Suite
internal struct CatchUpTests {
  @Test
  internal func idleInACallKeepsWorking() throws {
    var timeline = try working()
    #expect(timeline.catchUp(MacReading(now: at(8), inCall: true, idleSince: at(1))).isEmpty)
    #expect(timeline.phase(at: at(8)) == .working)
  }

  @Test
  internal func idleInAHeldMeetingWithNoCallRests() throws {
    var timeline = try working()
    let events = timeline.catchUp(MacReading(now: at(8), heldMeetingDay: "2027-01-15", idleSince: at(3)))
    #expect(events == [.sectionEnded(label: "Code", outcome: .rested, breakMinutes: nil, at: at(3))])
  }

  @Test
  internal func aWorkSessionThatRanOutWhileIdleStillGetsItsBreak() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), idleSince: at(10)))
    #expect(breakOf(timeline)?.outcome == .missed)
  }

  @Test
  internal func idleCountsAfterAShortSleep() throws {
    var timeline = try working()
    let events = timeline.catchUp(MacReading(now: at(10), slept: .seconds(120), idleSince: at(4)))
    #expect(events == [.sectionEnded(label: "Code", outcome: .rested, breakMinutes: nil, at: at(4))])
  }

  @Test
  internal func sleepEndsTheHoldOfACallThatIsOnAtWake() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    _ = timeline.catchUp(MacReading(now: at(23), slept: .seconds(120), inCall: true))
    #expect(breakOf(timeline)?.startedAt == at(21))
  }

  @Test
  internal func sleepUnderASecondIsClockNoise() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), slept: .milliseconds(900), inCall: true))
    #expect(timeline.phase(at: at(20)) == .callHold)
  }

  @Test
  internal func anEventLimitsAWorkSessionThatOutlastedSleep() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(8), slept: .seconds(120), nextEventAt: at(25)))
    #expect(timeline.remaining(at: at(8)) == .seconds(7 * 60))
  }

  @Test
  internal func anEventLimitsTheWorkSessionThatStartsOnWake() throws {
    let sections = [PlannedSection(label: "Draft", minutes: 20), PlannedSection(label: "Edit", minutes: 25)]
    var timeline = Timeline()
    _ = try timeline.start(Plan(task: "Spec", sections: sections), at: at(0))
    _ = timeline.catchUp(MacReading(now: at(20)))
    _ = try timeline.setIntention("Edit", at: at(20))
    _ = timeline.catchUp(MacReading(now: at(50), slept: .seconds(29 * 60), nextEventAt: at(75)))
    #expect(timeline.remaining(at: at(50)) == .seconds(15 * 60))
  }

  @Test
  internal func anEventLimitsAWorkSessionInACall() throws {
    var timeline = try working()
    let reading = MacReading(now: at(8), inCall: true, idleSince: at(1), nextEventAt: at(25))
    #expect(timeline.catchUp(reading).isEmpty)
    #expect(timeline.remaining(at: at(8)) == .seconds(7 * 60))
  }
}
