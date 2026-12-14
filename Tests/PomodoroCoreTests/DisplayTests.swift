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
    (.meetingHold, .seconds(90), "Meeting 2m"),
  ])
  internal func menuTitleShowsTimeLeft(phase: Phase, remaining: Duration?, title: String) {
    #expect(Display.menuTitle(phase: phase, remaining: remaining) == title)
  }

  @Test(arguments: [
    (Phase.working, String?("DEV-1 Fix"), String?("DEV-1 Fix")), (.warning, "DEV-1 Fix", "DEV-1 Fix"),
    (.callHold, "Notes", "Notes"), (.meetingHold, "Notes", "Notes"), (.onBreak, "DEV-1 Fix", nil), (.idle, nil, nil),
  ])
  internal func badgeShowsTheLabelOnlyWhileASessionRuns(phase: Phase, label: String?, text: String?) {
    #expect(Display.badgeText(phase: phase, label: label) == text)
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
    (BusyTimes.Source.ok, nil), (.notSetUp, "Calendar: not set up. Run pomo settings set-journal"),
    (.notConnected, "Calendar: not connected. Link Google Calendar in the Journal"),
    (.unreachable, "Calendar: unreachable. The Journal or Google Calendar failed to answer"),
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
}
