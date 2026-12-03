import PomodoroCore
import Testing

@Suite
internal struct BreakLengthTests {
  @Test(arguments: [10, 30, 31, 45])
  internal func everyBreakIsFiveMinutes(sectionMinutes: Int) throws {
    var timeline = try working(minutes: sectionMinutes, autoStarted: false)
    _ = try timeline.finishSection(at: at(5))
    #expect(breakOf(timeline)?.endsAt == at(10))
  }

  @Test
  internal func restingTakesFiveMinutesOfIdle() throws {
    var timeline = try working()
    #expect(timeline.idle(since: at(1), at: at(5.9)).isEmpty)
    #expect(!timeline.idle(since: at(1), at: at(6)).isEmpty)
  }
}
