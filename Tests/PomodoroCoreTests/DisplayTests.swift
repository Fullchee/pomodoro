import PomodoroCore
import Testing

internal struct DisplayTests {
  @Test
  internal func extendTitleNamesWhatIsLeft() {
    #expect(Display.extendTitle(left: 2) == "Add 30 min (2 left today)")
  }

  @Test(arguments: [
    (Duration.seconds(1_500), "25:00"), (.milliseconds(59_001), "1:00"), (.seconds(9), "0:09"), (.zero, "0:00"),
    (.seconds(-3), "0:00"),
  ])
  internal func clockRoundsUpToWholeSeconds(duration: Duration, text: String) {
    #expect(Display.clock(duration) == text)
  }

  @Test(arguments: [
    (Duration.seconds(1_500), "25m"), (.seconds(1_441), "25m"), (.seconds(1_440), "24m"), (.milliseconds(1), "1m"),
    (.zero, "0m"), (.seconds(-3), "0m"),
  ])
  internal func minutesRoundsUpToWholeMinutes(duration: Duration, text: String) {
    #expect(Display.minutes(duration) == text)
  }

  @Test(arguments: [
    (Phase.idle, nil, ""), (.working, Duration.seconds(600), "10m"), (.warning, .seconds(60), "1m"),
    (.onBreak, .seconds(299), "Break 5m"), (.callHold, .seconds(90), "Call 2m"),
  ])
  internal func menuTitleShowsTimeLeft(phase: Phase, remaining: Duration?, title: String) {
    #expect(Display.menuTitle(phase: phase, remaining: remaining) == title)
  }

  @Test
  internal func lockShowsMissedSections() {
    #expect(
      Display.lockLines(label: "Email", outcome: .missed, remaining: .seconds(300), holdsForIntention: false)
        == ["Break", "5m", "Email", "Section ran out of time"])
  }

  @Test
  internal func lockOmitsTheMissedLineForADoneSection() {
    #expect(
      Display.lockLines(label: "Email", outcome: .done, remaining: .seconds(300), holdsForIntention: false)
        == ["Break", "5m", "Email"])
  }

  @Test(arguments: [(Duration.milliseconds(1), 1), (.seconds(60), 60), (.zero, 0), (.seconds(-5), 0)])
  internal func wholeSecondsRoundsUp(duration: Duration, seconds: Int) {
    #expect(Display.wholeSeconds(duration) == seconds)
  }

  @Test(arguments: [
    (WarningLevel.quiet, nil), (.notice, "Break in 5m. Wrap up."), (.urgent, "Break in 5m. Save your work now."),
    (.countdown, "Locking in 5:00"),
  ])
  internal func warningTextPerLevel(level: WarningLevel, text: String?) {
    #expect(Display.warningText(level, remaining: .seconds(300)) == text)
  }

  @Test
  internal func checkInChoicesRunStormToSun() {
    #expect(Display.checkInChoices.map(\.score) == Array(1...8))
    #expect(Display.checkInChoices.map(\.title).first == "1 Storm")
    #expect(Display.checkInChoices.map(\.title)[3] == "4 Rain")
    #expect(Display.checkInChoices.map(\.title).last == "8 Sun")
  }
}
