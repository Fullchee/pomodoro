import Testing

@testable import PomodoroCore

@Suite
internal struct DisplayCalendarTests {
  @Test(arguments: [
    (BusyTimes.Source.notSetUp, "Calendar: not set up. Run pomo settings set-journal"),
    (.notConnected, "Calendar: not connected. Link Google Calendar in the Journal"),
    (.unreachable, "Calendar: unreachable. The Journal or Google Calendar failed to answer"),
    (.notAllowed, "Calendar: not allowed. Turn on Pomodoro in Privacy & Security > Calendars"),
    (.unknown, "Calendar: not read yet"),
  ])
  internal func aCalendarProblemSaysWhy(source: BusyTimes.Source, line: String) {
    #expect(Display.calendarLine(source) == line)
  }

  @Test
  internal func aReadCalendarNeedsNoLine() {
    #expect(Display.calendarLine(.ok) == nil)
  }
}
