import Testing

@testable import PomoCLI

internal struct StatusCalendarTests {
  @Test
  internal func statusSaysWhenTheCalendarIsNotReadYet() async throws {
    let terminal = try Terminal(macCalendarRead: false)
    #expect(await terminal.run("status") == 0)
    #expect(terminal.out == "Idle.\nCalendar: not read yet")
  }
}
