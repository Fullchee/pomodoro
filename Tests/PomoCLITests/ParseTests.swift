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
    (["extend"], .run(.request(.extend), json: false)),
    (["start"], .run(.request(.start(minutes: 25, label: nil)), json: false)),
    (
      ["start", "--minutes", "15", "--label", "Email"], .run(.request(.start(minutes: 15, label: "Email")), json: false)
    ),
    (["plan", "-"], .run(.plan(source: "-"), json: false)),
    (["settings"], .run(.request(.settings), json: false)),
    (
      ["settings", "set", "shortBreakMinutes", "6"],
      .run(.setSetting(name: "shortBreakMinutes", value: 6), json: false)
    ),
    (["settings", "set-password"], .run(.setPassword, json: false)),
    (["settings", "set-alerts"], .run(.setAlerts, json: false)),
    (["settings", "set-journal"], .run(.setJournal, json: false)),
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
    (["skip"], .refusedCommand("skip")),
    (["stop"], .refusedCommand("stop")),
    (["pause"], .refusedCommand("pause")),
    (["frobnicate"], .unknownCommand("frobnicate")),
    (["status", "now"], .unexpected("now")),
    (["start", "--minutes"], .missingValue("--minutes")),
    (["start", "--minutes", "ten"], .notANumber("ten")),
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
    #expect(UsageError.refusedCommand("skip").description.contains("re-plan after the break"))
  }

  @Test(arguments: [
    UsageError.missingCommand, .unknownCommand("x"), .unexpected("x"), .missingValue("x"), .notANumber("x"),
  ])
  internal func everyUsageErrorExplainsItself(error: UsageError) {
    #expect(!error.description.isEmpty)
  }
}
