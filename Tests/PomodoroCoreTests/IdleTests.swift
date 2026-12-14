import PomodoroCore
import Testing

@Suite
internal struct IdleTests {
  @Test
  internal func idleAsLongAsTheBreakRestsTheSection() throws {
    var timeline = try working()
    let events = timeline.idle(since: at(3), at: at(8))
    #expect(events == [.sectionEnded(label: "Code", outcome: .rested, at: at(3))])
    #expect(timeline.state == .idle)
  }

  @Test
  internal func shorterIdleKeepsWorking() throws {
    var timeline = try working()
    #expect(timeline.idle(since: at(3), at: at(7)).isEmpty)
  }

  @Test
  internal func onlyIdleInsideTheSectionCounts() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Code", minutes: 20), at: at(10))
    #expect(timeline.idle(since: at(0), at: at(14)).isEmpty)
    #expect(
      timeline.idle(since: at(0), at: at(15)) == [.sectionEnded(label: "Code", outcome: .rested, at: at(10))])
  }

  @Test
  internal func idleOutsideASectionDoesNothing() {
    var timeline = Timeline()
    #expect(timeline.idle(since: at(0), at: at(60)).isEmpty)
  }
}
