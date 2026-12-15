import PomodoroCore
import Testing

internal struct DisplayTests {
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

  @Test(arguments: [
    (BusyTimes.Source.ok, nil),
    (.notAllowed, "Calendar: not allowed. Turn on Pomodoro in Privacy & Security > Calendars"),
    (.unknown, "Calendar: not read yet"),
  ])
  internal func calendarLinePerSource(source: BusyTimes.Source, line: String?) {
    #expect(Display.calendarLine(source) == line)
  }

  @Test
  internal func checkInChoicesRunStormToSun() {
    #expect(Display.checkInChoices.map(\.score) == Array(1...8))
    #expect(Display.checkInChoices.map(\.title).first == "1 Storm")
    #expect(Display.checkInChoices.map(\.title)[3] == "4 Rain")
    #expect(Display.checkInChoices.map(\.title).last == "8 Sun")
  }

  @Test
  internal func theReviewPromptNamesTheSection() {
    #expect(Display.reviewPrompt(label: "Email") == "Did you do it? Email")
  }
}
