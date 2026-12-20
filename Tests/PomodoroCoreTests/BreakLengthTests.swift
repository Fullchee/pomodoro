import PomodoroCore
import Testing

@Suite
internal struct BreakLengthTests {
  @Test(arguments: [(10, 5), (25, 5), (26, 10), (45, 10)])
  internal func theBreakGrowsWithTheWorkSessionItFollows(workMinutes: Int, breakMinutes: Int) throws {
    var timeline = try working(minutes: workMinutes, autoStarted: false)
    let events = timeline.advance(to: at(Double(workMinutes)))
    #expect(events.last == .breakStarted(length: .seconds(breakMinutes * 60), at: at(Double(workMinutes))))
    #expect(breakOf(timeline)?.endsAt == at(Double(workMinutes + breakMinutes)))
  }

  @Test
  internal func endingEarlyCountsOnlyTheMinutesWorked() throws {
    var timeline = try working(minutes: 45, autoStarted: false)
    _ = try timeline.finishSection(at: at(20))
    #expect(breakOf(timeline)?.endsAt == at(25))
  }

  @Test
  internal func anExtendedWorkSessionGetsFifteenMinutes() throws {
    var timeline = try working(minutes: 10, autoStarted: false)
    _ = try timeline.extend(at: at(5))
    _ = timeline.advance(to: at(40))
    #expect(breakOf(timeline)?.endsAt == at(55))
  }

  @Test
  internal func anExtensionThatEndsABreakGetsFifteenMinutes() throws {
    var timeline = try working(minutes: 10, autoStarted: false)
    _ = timeline.advance(to: at(10))
    _ = try timeline.extend(at: at(11))
    _ = timeline.advance(to: at(41))
    #expect(breakOf(timeline)?.endsAt == at(56))
  }

  @Test
  internal func aCallHoldPastFortyFiveMinutesGetsFifteenMinutes() throws {
    var timeline = try working(minutes: 40, autoStarted: false)
    _ = timeline.advance(to: at(40), inCall: true)
    _ = timeline.advance(to: at(50), inCall: false)
    #expect(breakOf(timeline)?.endsAt == at(65))
  }

  @Test
  internal func restingTakesFiveMinutesOfIdle() throws {
    var timeline = try working()
    #expect(timeline.idle(since: at(1), at: at(5.9)).isEmpty)
    #expect(!timeline.idle(since: at(1), at: at(6)).isEmpty)
  }
}
