import PomodoroCore
import Testing

internal struct WarningTests {
  @Test
  internal func noBannerShowsBeforeTheFirstWarning() {
    var warning = Warning()
    #expect(warning.banner(for: left(301)) == nil)
    #expect(warning.banner(for: .clear) == nil)
  }

  @Test(arguments: [
    (300, WarningLevel.notice, "Your planned break starts in 5m."), (61, .notice, "Your planned break starts in 2m."),
    (60, .urgent, "Your planned break starts in 1m.\nA good moment to save your work."),
    (11, .urgent, "Your planned break starts in 1m.\nA good moment to save your work."),
    (10, .countdown, "Locking in 0:10"), (0, .countdown, "Locking in 0:00"),
  ])
  internal func theBannerGetsStrongerAsTimeRunsOut(seconds: Int, level: WarningLevel, text: String) {
    var warning = Warning()
    let banner = warning.banner(for: left(seconds))
    #expect(banner?.level == level)
    #expect(banner?.text == text)
  }

  @Test
  internal func onlyTheFiveAndOneMinuteWarningsOfferTheStoppingPoint() {
    var warning = Warning()
    let offers = [300, 60, 10].map { warning.banner(for: left($0))?.offersStoppingPoint }
    #expect(offers == [true, true, false])
  }

  @Test
  internal func aSoundPlaysOnceAtTheUrgentWarning() {
    var warning = Warning()
    let sounds = [300, 299, 60, 59, 10, 9].map { warning.banner(for: left($0))?.playsSound }
    #expect(sounds == [false, false, true, false, false, false])
  }

  @Test
  internal func everyWarningFollowsTheSameSchedule() {
    var warning = Warning()
    for _ in 1...3 {
      var starts: [WarningLevel: Int] = [:]
      for seconds in (0...301).reversed() {
        if let level = warning.banner(for: left(seconds))?.level, starts[level] == nil {
          starts[level] = seconds
        }
      }
      #expect(starts == [.notice: 300, .urgent: 60, .countdown: 10])
      _ = warning.banner(for: .lock(kBreakLock))
    }
  }

  @Test
  internal func theLevelNeverDropsDuringOneWarning() {
    var warning = Warning()
    _ = warning.banner(for: left(60))
    let banner = warning.banner(for: left(61))
    #expect(banner?.level == .urgent)
    #expect(banner?.playsSound == false)
  }

  @Test(arguments: [AppScreen.Content.clear, .lock(kBreakLock)])
  internal func theNextWarningStartsOverAfterAnythingElseShows(between: AppScreen.Content) {
    var warning = Warning()
    _ = [60, 10].map { warning.banner(for: left($0)) }
    #expect(warning.banner(for: between) == nil)
    let next = [200, 60].map { warning.banner(for: left($0)) }
    #expect(next.map { $0?.level } == [.notice, .urgent])
    #expect(next.map { $0?.playsSound } == [false, true])
  }
}

private let kBreakLock = LockScreen(
  lines: ["Break"],
  phase: .review,
  breakLeft: Rules.breakLength,
  nextSection: nil,
  checkInDue: false,
  review: nil,
  intentionDue: false,
  prefill: nil,
  extendsBreak: true,
  extendTitle: nil
)

private func left(_ seconds: Int) -> AppScreen.Content {
  .warning(remaining: .seconds(seconds), rules: Rules())
}
