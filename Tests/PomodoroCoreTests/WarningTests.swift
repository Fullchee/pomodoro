import PomodoroCore
import Testing

struct WarningTests {
  @Test(arguments: [
    (301, WarningLevel.none), (300, .notice), (61, .notice), (60, .urgent), (11, .urgent), (10, .countdown),
    (0, .countdown),
  ])
  func levelGetsStrongerAsTimeRunsOut(seconds: Int, level: WarningLevel) {
    #expect(Rules().warningLevel(remaining: .seconds(seconds)) == level)
  }

  @Test func trackerFiresEachLevelOnce() {
    var tracker = WarningTracker()
    let fired = [300, 299, 60, 59, 10, 9].map { tracker.update(remaining: .seconds($0), rules: Rules()) }
    #expect(fired == [.notice, nil, .urgent, nil, .countdown, nil])
  }

  @Test func trackerJumpsStraightToTheLevelAfterASkip() {
    var tracker = WarningTracker()
    #expect(tracker.update(remaining: .seconds(5), rules: Rules()) == .countdown)
  }

  @Test func trackerStaysQuietOutsideTheWarning() {
    var tracker = WarningTracker()
    #expect(tracker.update(remaining: .seconds(600), rules: Rules()) == nil)
  }

  @Test func resetLetsTheNextSectionWarnAgain() {
    var tracker = WarningTracker()
    _ = tracker.update(remaining: .seconds(5), rules: Rules())
    tracker.reset()
    #expect(tracker.update(remaining: .seconds(200), rules: Rules()) == .notice)
  }
}
