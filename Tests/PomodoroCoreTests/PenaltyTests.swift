import PomodoroCore
import Testing

@Suite
internal struct PenaltyTests {
  @Test
  internal func eachTamperAddsUpToTheCap() {
    var timeline = Timeline()
    timeline.addTamperPenalty()
    #expect(timeline.penaltyMinutes == 5)
    for _ in 1...10 { timeline.addTamperPenalty() }
    #expect(timeline.penaltyMinutes == 30)
  }

  @Test
  internal func theNextBreakTakesThePenalty() throws {
    var timeline = try working()
    timeline.addTamperPenalty()
    #expect(timeline.breakLength(afterSectionMinutes: 20) == .seconds(10 * 60))
    _ = try timeline.finishSection(at: at(5))
    #expect(breakOf(timeline)?.endsAt == at(15))
    #expect(timeline.penalty == .zero)
  }

  @Test
  internal func restingNeedsThePenaltyTooAndServesIt() throws {
    var timeline = try working()
    timeline.addTamperPenalty()
    #expect(timeline.idle(since: at(1), at: at(6)).isEmpty)
    #expect(!timeline.idle(since: at(1), at: at(11)).isEmpty)
    #expect(timeline.penalty == .zero)
  }

  @Test
  internal func aPenaltyCarriesIntoANewTimeline() {
    #expect(Timeline(penalty: .seconds(600)).penaltyMinutes == 10)
  }
}
