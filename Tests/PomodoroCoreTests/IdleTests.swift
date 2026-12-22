import PomodoroCore
import Testing

@Suite
internal struct IdleTests {
  @Test
  internal func idleAsLongAsTheBreakRestsTheSection() throws {
    var timeline = try working()
    let events = timeline.catchUp(MacReading(now: at(8), idleSince: at(3)))
    #expect(events == [.sectionEnded(label: "Code", outcome: .rested, breakMinutes: nil, at: at(3))])
    #expect(timeline.state == .idle)
  }

  @Test
  internal func shorterIdleKeepsWorking() throws {
    var timeline = try working()
    #expect(timeline.catchUp(MacReading(now: at(7), idleSince: at(3))).isEmpty)
  }

  @Test
  internal func onlyIdleInsideTheSectionCounts() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Code", minutes: 20), at: at(10))
    #expect(timeline.catchUp(MacReading(now: at(14), idleSince: at(0))).isEmpty)
    let events = timeline.catchUp(MacReading(now: at(15), idleSince: at(0)))
    #expect(events == [.sectionEnded(label: "Code", outcome: .rested, breakMinutes: nil, at: at(10))])
  }

  @Test
  internal func idleOutsideASectionDoesNothing() {
    var timeline = Timeline()
    #expect(timeline.catchUp(MacReading(now: at(60), idleSince: at(0))).isEmpty)
  }
}
