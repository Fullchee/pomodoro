import Testing

@testable import PomoCLI

internal struct PomoExtendTests {
  @Test
  internal func extendOutsideTheWorkDayIsRefused() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("start", "--label", "Email") == 0)
    // The still wall clock reads 19:00 in Toronto, after the work day.
    #expect(await terminal.run("extend") == 1)
    #expect(terminal.err.contains("Monday to Friday, 9:00-17:00"))
  }
}
