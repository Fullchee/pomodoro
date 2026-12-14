import Foundation
import Testing

@testable import PomoCLI
@testable import PomodoroCore

internal struct MeetingHoldCLITests {
  @Test
  internal func meetingPatternsNeedThePasswordAndShowWithoutIt() async throws {
    let terminal = try Terminal()
    terminal.type("", "holder", "holder")
    _ = await terminal.run("settings", "set-password")
    terminal.type("holder")
    #expect(await terminal.run("settings", "set-meeting-patterns", "Sprint planning", "1:1") == 0)
    #expect(await terminal.run("settings") == 0)
    #expect(terminal.out.contains("meetingPatterns = \"Sprint planning\", \"1:1\""))
    #expect(await terminal.run("settings", "--json") == 0)
    #expect(terminal.out.contains("\"meetingPatterns\" : ["))
    #expect(terminal.out.contains("\"busyAccounts\" : ["))
    #expect(try JSONDecoder().decode(Rules.self, from: Data(terminal.out.utf8)) == Rules())
    terminal.type("holder")
    #expect(await terminal.run("settings", "set-meeting-patterns") == 0)
    #expect(terminal.out.contains("meetingPatterns = none"))
  }

  @Test
  internal func meetingHoldText() throws {
    var timeline = Timeline()
    let start = MonotonicInstant(nanoseconds: 0)
    _ = try timeline.start(.single(label: "Notes", minutes: 10), at: start)
    _ = timeline.advance(to: start + .seconds(600), heldMeetingDay: "2027-01-15")
    var status = Status(timeline, at: start + .seconds(600))
    status.meetingHoldToday = .used
    #expect(
      Output.text(status)
        == "Notes ran out during a Held meeting (1 of 1, task Notes). "
        + "The 5 min break starts when the meeting ends, or in 30:00.\nMeeting hold: used today.")
  }

  @Test(arguments: [
    (MeetingHoldToday.off, nil), (.unused, "Meeting hold: unused today."), (.used, "Meeting hold: used today."),
  ])
  internal func meetingHoldLine(today: MeetingHoldToday, line: String?) {
    var status = Status(Timeline(), at: MonotonicInstant(nanoseconds: 0))
    status.meetingHoldToday = today
    #expect(Output.text(status) == (["Idle.", line].compactMap(\.self).joined(separator: "\n")))
  }
}
