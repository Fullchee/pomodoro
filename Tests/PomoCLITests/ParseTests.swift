import Foundation
import Synchronization
import Testing

@testable import PomoCLI
@testable import PomodoroCore

@Suite
internal struct ParseTests {
  @Test(arguments: [
    (["status"], Parsed.run(.request(.status), json: false)),
    (["status", "--json"], .run(.request(.status), json: true)),
    (["--json", "done"], .run(.request(.done), json: true)),
    (["start", "--label", "Email"], .run(.request(.start(minutes: 25, label: "Email")), json: false)),
    (
      ["start", "--minutes", "15", "--label", "Email"], .run(.request(.start(minutes: 15, label: "Email")), json: false)
    ),
    (["plan", "-"], .run(.plan(source: "-"), json: false)),
    (["settings"], .run(.request(.settings), json: false)),
    (
      ["settings", "set", "calendarGapMinutes", "6"],
      .run(.setSetting(name: "calendarGapMinutes", value: 6), json: false)
    ),
    (["settings", "set-password"], .run(.setPassword, json: false)),
    (["settings", "set-alerts"], .run(.setAlerts, json: false)),
    (["settings", "set-journal"], .run(.setJournal, json: false)),
    (
      ["settings", "set-meeting-patterns", "Sprint planning", "1:1"],
      .run(.setMeetingPatterns(["Sprint planning", "1:1"]), json: false)
    ),
    (["settings", "set-meeting-patterns", "--json"], .run(.setMeetingPatterns([]), json: true)),
    (["settings", "set-busy-accounts", "work@example.com"], .run(.setBusyAccounts(["work@example.com"]), json: false)),
    (["context", "--json"], .run(.request(.context), json: true)),
    (["uninstall"], .run(.uninstall, json: false)),
    (["help"], .help),
    (["--help"], .help),
  ])
  internal func parses(arguments: [String], parsed: Parsed) throws {
    #expect(try parse(arguments) == parsed)
  }

  @Test(arguments: [
    ([], UsageError.missingCommand),
    (["extend"], .refusedCommand("extend")),
    (["skip"], .refusedCommand("skip")),
    (["stop"], .refusedCommand("stop")),
    (["pause"], .refusedCommand("pause")),
    (["frobnicate"], .unknownCommand("frobnicate")),
    (["status", "now"], .unexpected("now")),
    (["start", "--minutes"], .missingValue("--minutes")),
    (["start", "--minutes", "ten"], .notANumber("ten")),
    (["start"], .missingLabel),
    (["start", "--minutes", "15"], .missingLabel),
    (["start", "--seconds", "10"], .unexpected("--seconds")),
    (["plan"], .missingValue("plan")),
    (["settings", "set", "x"], .missingValue("settings set")),
    (["settings", "reset"], .unexpected("reset")),
  ])
  internal func refuses(arguments: [String], error: UsageError) {
    #expect(throws: error) { try parse(arguments) }
  }

  @Test
  internal func refusedCommandsExplainWhy() {
    #expect(UsageError.refusedCommand("extend").description.contains("no command adds time"))
  }

  @Test(arguments: [
    UsageError.missingCommand, .missingLabel, .unknownCommand("x"), .unexpected("x"), .missingValue("x"),
    .notANumber("x"),
  ])
  internal func everyUsageErrorExplainsItself(error: UsageError) {
    #expect(!error.description.isEmpty)
  }
}
