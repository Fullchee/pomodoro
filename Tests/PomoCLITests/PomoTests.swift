import Foundation
@testable import PomoCLI
@testable import PomodoroCore
import Synchronization
import Testing

/// The CLI tests never tick, so the host is never checked.
struct StillHost: HostState {
  var wallClock: Date { Date(timeIntervalSince1970: 0) }
  var timeZone: String { "UTC" }
  var online: Bool { true }
  var userLoggedIn: Bool { true }
  func fileExists(_ path: String) -> Bool { true }
}

struct SilentHTTP: HTTPClient {
  func send(_ request: URLRequest) async throws -> HTTPResponse { HTTPResponse(status: 200) }
}

/// Runs `pomo` against a real `DaemonService` over the in-process transport.
final class Terminal: Sendable {
  private let state = Mutex<(out: [String], err: [String], passwords: [String?], files: [String: Data])>(
    ([], [], [], [:]))
  let clock = FakeClock()
  let service: DaemonService

  init() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: "pomo-cli-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    service = DaemonService(
      clock: clock, host: StillHost(), http: SilentHTTP(), store: FileDaemonStore(directory: directory),
      bootSession: "boot", passwordIterations: 1_000, log: { _ in })
  }

  var out: String { state.withLock { $0.out.joined(separator: "\n") } }
  var err: String { state.withLock { $0.err.joined(separator: "\n") } }

  func type(_ passwords: String?...) {
    state.withLock { $0.passwords = passwords }
  }

  func file(_ path: String, _ text: String) {
    state.withLock { $0.files[path] = Data(text.utf8) }
  }

  func run(_ arguments: String...) async -> Int32 {
    state.withLock {
      $0.out = []
      $0.err = []
    }
    let io = Pomo.IO(
      readFile: { path in
        guard let data = self.state.withLock({ $0.files[path] }) else { throw CocoaError(.fileNoSuchFile) }
        return data
      },
      readPassword: { _ in self.state.withLock { $0.passwords.isEmpty ? nil : $0.passwords.removeFirst() } },
      out: { line in self.state.withLock { $0.out.append(line) } },
      err: { line in self.state.withLock { $0.err.append(line) } })
    return await Pomo.run(arguments, client: DaemonClient(transport: InProcessTransport(service: service)), io: io)
  }
}

struct ParseTests {
  @Test(arguments: [
    (["status"], Parsed.run(.status, json: false)),
    (["status", "--json"], .run(.status, json: true)),
    (["--json", "done"], .run(.done, json: true)),
    (["start"], .run(.start(minutes: 25, label: nil), json: false)),
    (["start", "--minutes", "15", "--label", "Email"], .run(.start(minutes: 15, label: "Email"), json: false)),
    (["plan", "-"], .run(.plan(source: "-"), json: false)),
    (["settings"], .run(.settings, json: false)),
    (["settings", "set", "shortBreakMinutes", "6"], .run(.setSetting(name: "shortBreakMinutes", value: 6), json: false)),
    (["settings", "set-password"], .run(.setPassword, json: false)),
    (["settings", "set-alerts"], .run(.setAlerts, json: false)),
    (["settings", "set-journal"], .run(.setJournal, json: false)),
    (["context", "--json"], .run(.context, json: true)),
    (["uninstall"], .run(.uninstall, json: false)),
    (["help"], .help),
    (["--help"], .help),
  ])
  func parses(arguments: [String], parsed: Parsed) throws {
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
    (["start", "--seconds", "10"], .unexpected("--seconds")),
    (["plan"], .missingValue("plan")),
    (["settings", "set", "x"], .missingValue("settings set")),
    (["settings", "reset"], .unexpected("reset")),
  ])
  func refuses(arguments: [String], error: UsageError) {
    #expect(throws: error) { try parse(arguments) }
  }

  @Test func refusedCommandsExplainWhy() {
    #expect(UsageError.refusedCommand("extend").description.contains("no command adds time"))
  }

  @Test(arguments: [
    UsageError.missingCommand, .unknownCommand("x"), .unexpected("x"), .missingValue("x"), .notANumber("x"),
  ])
  func everyUsageErrorExplainsItself(error: UsageError) {
    #expect(!error.description.isEmpty)
  }
}

struct PomoTests {
  @Test func helpPrintsUsage() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("help") == 0)
    #expect(terminal.out.hasPrefix("Usage: pomo"))
  }

  @Test func badUsageExitsTwo() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("extend") == 2)
    #expect(terminal.err.contains("no command adds time"))
    #expect(terminal.err.contains("Usage: pomo"))
  }

  @Test func statusWhenIdle() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("status") == 0)
    #expect(terminal.out == "Idle.")
  }

  @Test func startThenStatusAsJSON() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("start", "--minutes", "20", "--label", "Email") == 0)
    #expect(terminal.out == "Working on Email (1 of 1, task Email): 20:00 left. Then a 5 min break.")
    #expect(await terminal.run("status", "--json") == 0)
    let status = try JSONDecoder().decode(Status.self, from: Data(terminal.out.utf8))
    #expect(status.phase == .working)
    #expect(status.section?.label == "Email")
    #expect(terminal.out.contains("\"phase\" : \"working\""))
  }

  @Test func ruleBreakingStartNamesTheRule() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("start", "--minutes", "60", "--json") == 1)
    #expect(terminal.err.contains("\"error\""))
    #expect(terminal.err.contains("10-45 min"))
  }

  @Test func planRunsThreeSections() async throws {
    let terminal = try Terminal()
    terminal.file(
      "plan.json",
      #"{"task": "M2", "sections": [{"label": "A", "minutes": 20}, {"label": "B", "minutes": 20}, {"label": "C", "minutes": 10}]}"#
    )
    #expect(await terminal.run("plan", "plan.json") == 0)
    #expect(terminal.out == "Working on A (1 of 3, task M2): 20:00 left. Then a 5 min break.")
    terminal.clock.advance(by: .seconds(25 * 60))
    _ = await terminal.run("status")
    #expect(terminal.out.hasPrefix("Working on B (2 of 3"))
  }

  @Test func planWithABadSectionIsRejected() async throws {
    let terminal = try Terminal()
    terminal.file("plan.json", #"{"task": "M2", "sections": [{"label": "A", "minutes": 50}]}"#)
    #expect(await terminal.run("plan", "plan.json") == 1)
    #expect(terminal.err == "Plan rejected: Section 1 is 50 min; sections must be 10-45 min.")
  }

  @Test func unreadablePlanFiles() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("plan", "missing.json") == 1)
    #expect(terminal.err.hasPrefix("Can't read the plan: missing.json"))
    terminal.file("bad.json", #"{"task": "M2"}"#)
    #expect(await terminal.run("plan", "bad.json") == 1)
    #expect(terminal.err.hasPrefix("Can't read the plan: not a plan"))
  }

  @Test func doneShowsTheBreak() async throws {
    let terminal = try Terminal()
    _ = await terminal.run("start", "--minutes", "10")
    #expect(await terminal.run("done") == 0)
    #expect(terminal.out == "On break after Untitled (1 of 1, task Untitled): 5:00 left.")
  }

  @Test func missedBreakSaysSo() async throws {
    let terminal = try Terminal()
    _ = await terminal.run("start", "--minutes", "10")
    terminal.clock.advance(by: .seconds(600))
    _ = await terminal.run("status")
    #expect(terminal.out.hasSuffix("5:00 left. Section ran out of time."))
  }

  @Test func settingsListsEveryValue() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("settings") == 0)
    #expect(terminal.out.contains("shortBreakMinutes = 5"))
    #expect(terminal.out.split(separator: "\n").count == Rules.settingNames.count)
    #expect(await terminal.run("settings", "--json") == 0)
    #expect(try JSONDecoder().decode(Rules.self, from: Data(terminal.out.utf8)) == Rules())
  }

  @Test func passwordFlow() async throws {
    let terminal = try Terminal()
    terminal.type("", "holder", "holder")
    #expect(await terminal.run("settings", "set-password") == 0)
    #expect(terminal.out == "OK")
    terminal.type("holder")
    #expect(await terminal.run("settings", "set", "shortBreakMinutes", "6") == 0)
    #expect(terminal.out.contains("shortBreakMinutes = 6"))
    terminal.type("guess")
    #expect(await terminal.run("settings", "set", "shortBreakMinutes", "7") == 1)
    #expect(terminal.err == "Wrong settings password.")
    terminal.type("holder", "next", "next")
    #expect(await terminal.run("settings", "set-password", "--json") == 0)
    #expect(terminal.out.contains("\"ok\" : true"))
  }

  @Test func mismatchedNewPasswords() async throws {
    let terminal = try Terminal()
    terminal.type("", "one", "two")
    #expect(await terminal.run("settings", "set-password") == 1)
    #expect(terminal.err == "The new passwords don't match.")
  }

  @Test func noTerminalForThePassword() async throws {
    let terminal = try Terminal()
    #expect(await terminal.run("uninstall") == 1)
    #expect(terminal.err == "The settings password must be typed at a terminal.")
  }

  @Test func uninstallAsksTheDaemon() async throws {
    let terminal = try Terminal()
    terminal.type("anything")
    #expect(await terminal.run("uninstall") == 0)
    _ = await terminal.run("start", "--minutes", "10")
    _ = await terminal.run("done")
    terminal.type("anything")
    #expect(await terminal.run("uninstall") == 1)
    #expect(terminal.err == "Not during a break. Nothing ends a break early.")
  }

  @Test func setAlertsFlow() async throws {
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

  @Test func setJournalFlow() async throws {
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

  @Test func contextAsTextAndJSON() async throws {
    let terminal = try Terminal()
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

  @Test func contextTextWithBusyTimesAndHistory() {
    let noon = Date(timeIntervalSince1970: 1_800_000_000 + 4 * 3600)  // 12:00Z, 07:00 in Toronto
    let busy = BusyTimes(
      day: "2027-01-15", source: .ok, busy: [BusyInterval(start: noon, end: noon.addingTimeInterval(1800))])
    let history = [
      FinishedSection(
        clientID: UUID(), planID: UUID(), task: "T", label: "A", plannedMinutes: 25, startedAt: noon,
        endedAt: noon.addingTimeInterval(20 * 60), outcome: .done),
      FinishedSection(
        clientID: UUID(), planID: UUID(), task: "T", label: "B", plannedMinutes: 25, startedAt: noon,
        endedAt: noon.addingTimeInterval(25 * 60), outcome: .missed),
    ]
    let context = PlanContext(
      now: noon, busy: busy, zone: .storm, rules: Rules(), status: Status(Timeline(), at: MonotonicInstant(nanoseconds: 0)),
      history: history)
    let text = Output.text(context)
    #expect(text.contains("Day 2027-01-15. Busy (Toronto): 07:00-07:30\n"))
    #expect(text.contains("Today's newest Check-in: Storm. Sections: 10-25 min"))
    #expect(text.contains("Last 30 days: 2 sections, 1 on time, 1 missed; 50 min planned, 45 min actual."))
  }

  @Test func callHoldAutoStartAndPenaltyText() throws {
    var timeline = Timeline()
    #expect(Output.text(Status(timeline, at: MonotonicInstant(nanoseconds: 0))) == "Idle.")
    timeline.addTamperPenalty()
    #expect(
      Output.text(Status(timeline, at: MonotonicInstant(nanoseconds: 0)))
        == "Idle. Tamper penalty: next break +5 min.")
    _ = try timeline.start(.single(minutes: 10, label: "Code"), autoStarted: true, at: MonotonicInstant(nanoseconds: 0))
    let start = MonotonicInstant(nanoseconds: 0)
    #expect(Output.text(Status(timeline, at: start)).hasSuffix("Then a 10 min break. Auto-started."))
    _ = timeline.advance(to: start + .seconds(600), inCall: true)
    #expect(
      Output.text(Status(timeline, at: start + .seconds(600)))
        == "Code ran out during a call (1 of 1, task Code). The 10 min break starts when the call ends, or in 30:00.")
  }

  @Test func okAndFailureTextAndJSON() {
    #expect(Output.text(.ok) == "OK")
    #expect(Output.text(.failure(.notWorking)) == "No section is running.")
    #expect(Output.json(DaemonResponse.failure(.notWorking)).contains("No section is running."))
  }
}
