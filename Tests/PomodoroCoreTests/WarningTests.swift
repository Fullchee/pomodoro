import PomodoroCore
import Testing

internal struct WarningTests {
  @Test(arguments: [
    (301, WarningLevel.quiet), (300, .notice), (61, .notice), (60, .urgent), (11, .urgent), (10, .countdown),
    (0, .countdown),
  ])
  internal func levelGetsStrongerAsTimeRunsOut(seconds: Int, level: WarningLevel) {
    #expect(Rules().warningLevel(remaining: .seconds(seconds)) == level)
  }

  @Test
  internal func trackerFiresEachLevelOnce() {
    var tracker = WarningTracker()
    let fired = [300, 299, 60, 59, 10, 9].map { tracker.update(remaining: .seconds($0), rules: Rules()) }
    #expect(fired == [.notice, nil, .urgent, nil, .countdown, nil])
  }

  @Test
  internal func trackerJumpsStraightToTheLevelAfterASkip() {
    var tracker = WarningTracker()
    #expect(tracker.update(remaining: .seconds(5), rules: Rules()) == .countdown)
  }

  @Test
  internal func trackerStaysQuietOutsideTheWarning() {
    var tracker = WarningTracker()
    #expect(tracker.update(remaining: .seconds(600), rules: Rules()) == nil)
  }

  @Test
  internal func resetLetsTheNextSectionWarnAgain() {
    var tracker = WarningTracker()
    _ = tracker.update(remaining: .seconds(5), rules: Rules())
    tracker.reset()
    #expect(tracker.update(remaining: .seconds(200), rules: Rules()) == .notice)
  }

  @Test(arguments: [
    (WarningLevel.quiet, false), (.notice, true), (.urgent, true), (.countdown, false),
  ])
  internal func onlyTheFiveAndOneMinuteWarningsOfferIt(level: WarningLevel, offered: Bool) {
    #expect(level.offersStoppingPoint == offered)
  }
}
