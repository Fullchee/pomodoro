import Testing

@testable import PomoCLI

internal struct StatusCalendarTests {
  @Test
  internal func statusSaysWhenTheCalendarIsNotSetUp() async throws {
    let terminal = try Terminal(macCalendarRead: false)
    #expect(await terminal.run("status") == 0)
    #expect(terminal.out == "Idle.\nCalendar: not set up. Run pomo settings set-journal")
  }

  @Test
  internal func statusLeavesOutAReadCalendar() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("status") == 0)
    #expect(terminal.out == "Idle.")
  }
}
