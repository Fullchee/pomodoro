public import Foundation
public import PomodoroCore

/// `pomo`: the agent and terminal entry point.
///
/// Every command prints JSON with `--json`.
public enum Pomo {
  /// Everything `pomo` touches outside the daemon, so tests can drive it.
  public struct Console: Sendable {
    /// Reads a file's contents.
    public var readFile: @Sendable (String) throws -> Data
    /// Shows the prompt and reads a line without echo. nil when no terminal is attached.
    public var readPassword: @Sendable (String) -> String?
    /// Writes a line to standard output.
    public var out: @Sendable (String) -> Void
    /// Writes a line to standard error.
    public var err: @Sendable (String) -> Void

    /// Creates a console from its file, password and output functions.
    @preconcurrency
    public init(
      readFile: @escaping @Sendable (String) throws -> Data,
      readPassword: @escaping @Sendable (String) -> String?,
      out: @escaping @Sendable (String) -> Void,
      err: @escaping @Sendable (String) -> Void
    ) {
      self.readFile = readFile
      self.readPassword = readPassword
      self.out = out
      self.err = err
    }
  }

  /// The help text `pomo` prints.
  public static let usage = """
    Usage: pomo <command> [--json]
      status                                 Current state, section, time left, next break
      context                                What an agent plans with: busy times, Check-in zone, \
    30 days of sections
      start --label "..." [--minutes N]    One-section plan (10-45 min, default 25)
      plan <file|->                          Start a plan: \
    {"task": "...", "sections": [{"label": "...", "minutes": 20}]}
      done                                   End the section now and start its break
      settings                               Show the settings
      settings set <name> <value>            Change a setting (asks for the settings password)
      settings set-password                  Set or change the settings password (holder only)
      settings set-alerts                    Set the ntfy topic URL and healthchecks.io ping URL (holder only)
      settings set-journal                   Set the Journal URL and Access service token (asks for the password)
      settings set-meeting-patterns ["..."]  Hold one break a day for events whose title contains one; none turns \
    it off (asks for the password)
      settings set-busy-accounts ["..."]     Only these Mac Calendar accounts count as busy; none counts every \
    calendar (asks for the password)
      uninstall                              Ask the daemon to allow `just uninstall` (asks for the password)
    """

  private static let usageExitCode: Int32 = 2

  /// Exit codes: 0 success, 1 the daemon refused or failed, 2 bad usage.
  public static func run(_ arguments: [String], client: DaemonClient, io: Console) async -> Int32 {
    let command: Command
    let json: Bool
    do {
      switch try parse(arguments) {
      case .help:
        io.out(usage)
        return 0

      case .run(let parsed, let wantsJSON):
        command = parsed
        json = wantsJSON
      }
    } catch {
      io.err("\(error)\n\n\(usage)")
      return usageExitCode
    }
    let request: DaemonRequest
    do {
      request = try makeRequest(command, io: io)
    } catch {
      io.err(json ? Output.json(["error": error.description]) : error.description)
      return 1
    }
    let response = await client.send(request)
    let text = json ? Output.json(response) : Output.text(response)
    if case .failure = response {
      io.err(text)
      return 1
    }
    io.out(text)
    return 0
  }

  private static func makeRequest(_ command: Command, io: Console) throws(CommandError) -> DaemonRequest {
    switch command {
    case .request(let request):
      return request

    case .plan(let source):
      return .plan(try readPlan(source, io: io))

    case .setSetting(let name, let value):
      return .changeSetting(name: name, value: value, password: try password("Settings password: ", io: io))

    case .setPassword:
      return try setPasswordRequest(io: io)

    case .setAlerts:
      let current = try password("Settings password: ", io: io)
      return .setAlerts(try alerts(io: io), password: current)

    case .uninstall:
      return .authorizeUninstall(password: try password("Settings password: ", io: io))

    case .setJournal:
      let current = try password("Settings password: ", io: io)
      return .setJournal(try journal(io: io), password: current)

    case .setMeetingPatterns(let patterns):
      return .setMeetingPatterns(patterns, password: try password("Settings password: ", io: io))

    case .setBusyAccounts(let accounts):
      return .setBusyAccounts(accounts, password: try password("Settings password: ", io: io))
    }
  }

  private static func setPasswordRequest(io: Console) throws(CommandError) -> DaemonRequest {
    let current = try password("Current password (blank if none is set): ", io: io)
    let new = try password("New password: ", io: io)
    guard try password("New password again: ", io: io) == new else { throw .passwordsDiffer }
    return .setPassword(current: current.isEmpty ? nil : current, new: new)
  }

  /// Typed without echo: the ntfy topic is the secret.
  private static func alerts(io: Console) throws(CommandError) -> AlertConfig {
    let ntfy = try url("ntfy topic URL, such as https://ntfy.sh/<topic> (blank for none): ", io: io)
    let healthcheck = try url("healthchecks.io ping URL (blank for none): ", io: io)
    return AlertConfig(ntfyURL: ntfy, healthcheckURL: healthcheck)
  }

  /// Typed without echo: the service token is a secret.
  ///
  /// A blank URL turns sync off.
  private static func journal(io: Console) throws(CommandError) -> JournalConfig? {
    guard
      let baseURL = try url("Journal URL, such as https://journal.example.workers.dev (blank turns sync off): ", io: io)
    else { return nil }
    let device = try password("Device name (blank for \(JournalConfig.defaultDevice)): ", io: io)
      .trimmingCharacters(in: .whitespaces)
    let clientID = try password("Access service token client id: ", io: io).trimmingCharacters(in: .whitespaces)
    let secret = try password("Access service token client secret: ", io: io).trimmingCharacters(in: .whitespaces)
    return JournalConfig(
      baseURL: baseURL,
      device: device.isEmpty ? JournalConfig.defaultDevice : device,
      clientID: clientID,
      clientSecret: secret
    )
  }

  private static func readPlan(_ source: String, io: Console) throws(CommandError) -> Plan {
    let data: Data
    do {
      data = try io.readFile(source)
    } catch {
      throw .unreadablePlan("\(source): \(error.localizedDescription)")
    }
    do {
      return try JSONDecoder().decode(Plan.self, from: data)
    } catch {
      throw .unreadablePlan("not a plan: \(error)")
    }
  }

  private static func url(_ prompt: String, io: Console) throws(CommandError) -> URL? {
    let entered = try password(prompt, io: io).trimmingCharacters(in: .whitespaces)
    guard !entered.isEmpty else {
      return nil
    }
    guard let url = URL(string: entered, encodingInvalidCharacters: false) else { throw .notAURL(entered) }
    return url
  }

  private static func password(_ prompt: String, io: Console) throws(CommandError) -> String {
    guard let entered = io.readPassword(prompt) else { throw .noTerminal }
    return entered
  }
}
