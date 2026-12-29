import Foundation
import Synchronization
import Testing

@testable import PomoCLI
@testable import PomodoroCore

internal struct PomoTests {
  @Test
  internal func helpPrintsUsage() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("help") == 0)
    #expect(terminal.out.hasPrefix("Usage: pomo"))
  }

  @Test
  internal func badUsageExitsTwo() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("skip") == 2)
    #expect(terminal.err.contains("re-plan after the break"))
    #expect(terminal.err.contains("Usage: pomo"))
  }

  @Test
  internal func statusWhenIdle() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("status") == 0)
    #expect(terminal.out == "Idle.")
  }

  @Test
  internal func startThenStatusAsJSON() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("start", "--minutes", "20", "--label", "Email") == 0)
    #expect(terminal.out == "Working on Email (1 of 1, task Email): 20:00 left. Then a 5 min break.")
    #expect(await terminal.run("status", "--json") == 0)
    let status = try JSONDecoder().decode(Status.self, from: Data(terminal.out.utf8))
    #expect(status.phase == .working)
    #expect(status.section?.label == "Email")
    #expect(terminal.out.contains("\"phase\" : \"working\""))
  }

  @Test
  internal func ruleBreakingStartNamesTheRule() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("start", "--label", "Email", "--minutes", "60", "--json") == 1)
    #expect(terminal.err.contains("\"error\""))
    #expect(terminal.err.contains("10-45 min"))
  }

  @Test
  internal func planRunsThreeSections() async throws {
    let terminal = try Terminal()
    terminal.file(
      "plan.json",
      #"{"task": "M2", "sections": [{"label": "A", "minutes": 20}, "#
        + #"{"label": "B", "minutes": 20}, {"label": "C", "minutes": 10}]}"#
    )
    #expect(await terminal.run("plan", "plan.json") == 0)
    #expect(terminal.out == "Working on A (1 of 3, task M2): 20:00 left. Then a 5 min break.")
    terminal.clock.advance(by: .seconds(20 * 60))
    _ = terminal.service.handle(.setIntention("B"), from: 0)
    terminal.clock.advance(by: .seconds(5 * 60))
    _ = await terminal.run("status")
    #expect(terminal.out.hasPrefix("Working on B (2 of 3"))
  }

  @Test
  internal func statusSaysTheLockWaitsForAnIntention() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("start", "--label", "Email", "--minutes", "10") == 0)
    terminal.clock.advance(by: .seconds(30 * 60))
    _ = await terminal.run("status")
    #expect(terminal.out.hasSuffix("time is up. The lock waits for your next intention."))
  }

  @Test
  internal func planWithABadSectionIsRejected() async throws {
    let terminal = try Terminal()
    terminal.file("plan.json", #"{"task": "M2", "sections": [{"label": "A", "minutes": 50}]}"#)
    #expect(await terminal.run("plan", "plan.json") == 1)
    #expect(terminal.err == "Plan rejected: Section 1 is 50 min; sections must be 10-45 min.")
  }

  @Test
  internal func unreadablePlanFiles() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("plan", "missing.json") == 1)
    #expect(terminal.err.hasPrefix("Can't read the plan: missing.json"))
    terminal.file("bad.json", #"{"task": "M2"}"#)
    #expect(await terminal.run("plan", "bad.json") == 1)
    #expect(terminal.err.hasPrefix("Can't read the plan: not a plan"))
  }

  @Test
  internal func doneShowsTheBreak() async throws {
    let terminal = try Terminal()
    _ = await terminal.run("start", "--label", "Email", "--minutes", "10")
    #expect(await terminal.run("done") == 0)
    #expect(terminal.out == "On break after Email (1 of 1, task Email): 5:00 left.")
  }

  @Test
  internal func missedBreakSaysSo() async throws {
    let terminal = try Terminal()
    _ = await terminal.run("start", "--label", "Email", "--minutes", "10")
    terminal.clock.advance(by: .seconds(600))
    _ = await terminal.run("status")
    #expect(terminal.out.hasSuffix("5:00 left. Section ran out of time."))
  }

  @Test
  internal func settingsListsEveryValue() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("settings") == 0)
    #expect(terminal.out.contains("calendarGapMinutes = 5"))
    #expect(terminal.out.split(separator: "\n").count == Rules.settingNames.count + 1)
    #expect(await terminal.run("settings", "--json") == 0)
    #expect(try JSONDecoder().decode(Rules.self, from: Data(terminal.out.utf8)) == Rules())
  }

  @Test
  internal func passwordFlow() async throws {
    let terminal = try Terminal()
    terminal.type("", "holder", "holder")
    #expect(await terminal.run("settings", "set-password") == 0)
    #expect(terminal.out == "OK")
    terminal.type("holder")
    #expect(await terminal.run("settings", "set", "calendarGapMinutes", "6") == 0)
    #expect(terminal.out.contains("calendarGapMinutes = 6"))
    terminal.type("guess")
    #expect(await terminal.run("settings", "set", "calendarGapMinutes", "7") == 1)
    #expect(terminal.err == "Wrong settings password.")
    terminal.type("holder", "next", "next")
    #expect(await terminal.run("settings", "set-password", "--json") == 0)
    #expect(terminal.out.contains("\"ok\" : true"))
  }

  @Test
  internal func mismatchedNewPasswords() async throws {
    let terminal = try Terminal()
    terminal.type("", "one", "two")
    #expect(await terminal.run("settings", "set-password") == 1)
    #expect(terminal.err == "The new passwords don't match.")
  }

  @Test
  internal func noTerminalForThePassword() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("uninstall") == 1)
    #expect(terminal.err == "The settings password must be typed at a terminal.")
  }

  @Test
  internal func uninstallAsksTheDaemon() async throws {
    let terminal = try Terminal()
    terminal.type("anything")
    #expect(await terminal.run("uninstall") == 0)
    _ = await terminal.run("start", "--label", "Email", "--minutes", "10")
    _ = await terminal.run("done")
    terminal.type("anything")
    #expect(await terminal.run("uninstall") == 1)
    #expect(terminal.err == "Not during a break.")
  }

  @Test
  internal func setAlertsFlow() async throws {
    let terminal = try Terminal()
    terminal.type("", "holder", "holder")
    _ = await terminal.run("settings", "set-password")
    terminal.type("holder", "https://ntfy.sh/secret", "")
    #expect(await terminal.run("settings", "set-alerts") == 0)
    terminal.type("holder", "http://ntfy.sh/secret", "")
    #expect(await terminal.run("settings", "set-alerts") == 1)
    #expect(terminal.err == "Alert URLs must be https: http://ntfy.sh/secret")
    terminal.type("holder", "not a url", "")
    #expect(await terminal.run("settings", "set-alerts") == 1)
    #expect(terminal.err == "Not a URL: not a url")
  }

  @Test
  internal func setJournalFlow() async throws {
    let terminal = try Terminal()
    terminal.type("", "holder", "holder")
    _ = await terminal.run("settings", "set-password")
    terminal.type("holder", "https://journal.example.dev", "", " id.access ", "shh")
    #expect(await terminal.run("settings", "set-journal") == 0)
    terminal.type("holder", "https://journal.example.dev", "Work Mac", "id", "shh")
    #expect(await terminal.run("settings", "set-journal") == 1)
    #expect(terminal.err.hasPrefix("The device name must be"))
    terminal.type("holder", "")
    #expect(await terminal.run("settings", "set-journal") == 0)
    terminal.type("holder", "https://journal.example.dev", "")
    #expect(await terminal.run("settings", "set-journal") == 1)
    #expect(terminal.err == "The settings password must be typed at a terminal.")
  }

  @Test
  internal func contextAsTextAndJSON() async throws {
    let terminal = try Terminal(macCalendarRead: false)
    #expect(await terminal.run("context") == 0)
    #expect(terminal.out.contains("(calendar unknown: plan as if there are no events)"))
    #expect(terminal.out.contains("No Check-in from the lock screen today. Sections: 10-45 min"))
    #expect(await terminal.run("context", "--json") == 0)
    #expect(terminal.out.contains(#""now" : "1970-01-01T00:00:00Z""#))
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let context = try decoder.decode(PlanContext.self, from: Data(terminal.out.utf8))
    #expect(context.maxSectionMinutes == 45)
    #expect(context.calendar == .unknown)
  }

  @Test
  internal func contextTextWithBusyTimesAndHistory() {
    let noon = Date(timeIntervalSince1970: 1_800_000_000 + 4 * 3_600)  // 12:00Z, 07:00 in Toronto
    let busy = BusyTimes(day: "2027-01-15", events: [workMeeting(at: noon)])
    let history = [
      FinishedSection(
        clientID: UUID(),
        planID: UUID(),
        task: "T",
        label: "A",
        plannedMinutes: 25,
        startedAt: noon,
        endedAt: noon.addingTimeInterval(20 * 60),
        outcome: .done
      ),
      FinishedSection(
        clientID: UUID(),
        planID: UUID(),
        task: "T",
        label: "B",
        plannedMinutes: 25,
        startedAt: noon,
        endedAt: noon.addingTimeInterval(25 * 60),
        outcome: .missed
      ),
    ]
    let context = PlanContext(
      now: noon,
      busy: busy,
      zone: .storm,
      rules: Rules(),
      meetingPatterns: ["Sprint planning"],
      status: Status(Timeline(), at: MonotonicInstant(nanoseconds: 0)),
      history: history
    )
    let text = Output.text(context)
    #expect(text.contains("Held meetings: titles containing \"Sprint planning\".\n"))
    #expect(text.contains("Day 2027-01-15. Busy (Toronto): 07:00-07:30\n"))
    #expect(text.contains("Today's newest Check-in: Storm. Sections: 10-25 min"))
    #expect(text.contains("Last 30 days: 2 sections, 1 on time, 1 ran out of time; 50 min planned, 45 min actual."))
  }

  @Test
  internal func callHoldAndAutoStartText() throws {
    var timeline = Timeline()
    #expect(Output.text(Status(timeline, at: MonotonicInstant(nanoseconds: 0))) == "Idle.")
    _ = try timeline.start(.single(label: "Code", minutes: 10), at: MonotonicInstant(nanoseconds: 0), autoStarted: true)
    let start = MonotonicInstant(nanoseconds: 0)
    #expect(Output.text(Status(timeline, at: start)).hasSuffix("Then a 5 min break. Auto-started."))
    let call = CallReading(micInUse: true, cameraInUse: false, micApps: ["us.zoom.xos"])
    _ = timeline.catchUp(MacReading(now: start + .seconds(600), call: call))
    #expect(
      Output.text(Status(timeline, at: start + .seconds(600)))
        == "Code ran out during a call (1 of 1, task Code). The 5 min break starts when the call ends, or in 30:00.")
  }

  @Test
  internal func okAndFailureTextAndJSON() {
    #expect(Output.text(.ok) == "OK")
    #expect(Output.text(.failure(.notWorking)) == "No section is running.")
    #expect(Output.json(DaemonResponse.failure(.notWorking)).contains("No section is running."))
  }
}

private let kHalfHourSeconds: TimeInterval = 1_800

/// A half-hour busy event in the work account.
private func workMeeting(at start: Date) -> CalendarEvent {
  CalendarEvent(
    title: "Meeting",
    start: start,
    end: start.addingTimeInterval(kHalfHourSeconds),
    isAllDay: false,
    showsAsFree: false,
    isDeclined: false,
    isCanceled: false,
    account: "work\(Rules.busyAccountDomain)"
  )
}
