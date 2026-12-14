import PomodoroCore
import Testing

@Suite
internal struct TakeoverTests {
  @Test
  internal func aPlanReplacesAFreshAutoStartFromItsStart() throws {
    var timeline = try working(minutes: 25, autoStarted: true)
    let events = try timeline.start(.single(label: "Plan", minutes: 40), at: at(3))
    #expect(
      events == [
        .autoStartReplaced(label: "Code", at: at(3)), .sectionStarted(label: "Plan", minutes: 40, at: at(0)),
      ])
    #expect(timeline.remaining(at: at(3)) == .seconds(37 * 60))
  }

  @Test
  internal func theWindowCloses() throws {
    var timeline = try working(minutes: 20, autoStarted: true)
    #expect(timeline.canStartPlan(at: at(4.9)))
    #expect(!timeline.canStartPlan(at: at(5)))
    #expect(throws: TimelineError.notIdle) { try timeline.start(.single(label: "Code"), at: at(5)) }
  }

  @Test
  internal func aManualSectionIsNeverReplaced() throws {
    var timeline = try working()
    #expect(!timeline.canStartPlan(at: at(1)))
    #expect(throws: TimelineError.notIdle) { try timeline.start(.single(label: "Code"), at: at(1)) }
  }

  @Test
  internal func aBadPlanLeavesTheAutoStartRunning() throws {
    var timeline = try working(minutes: 20, autoStarted: true)
    let before = timeline
    #expect(throws: TimelineError.invalidPlan(.noSections)) {
      try timeline.start(Plan(task: "x", sections: []), at: at(1))
    }
    #expect(timeline == before)
  }

  @Test
  internal func idleAndBreakStates() throws {
    #expect(Timeline().canStartPlan(at: at(0)))
    var timeline = try working()
    _ = try timeline.finishSection(at: at(1))
    #expect(!timeline.canStartPlan(at: at(1)))
  }
}
