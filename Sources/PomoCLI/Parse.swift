import PomodoroCore

private let kRefusedCommands: Set<String> = ["extend", "skip", "stop", "pause"]
/// Commands that take no arguments.
private let kBareCommands: [String: Command] = [
  "status": .request(.status), "context": .request(.context), "done": .request(.done), "uninstall": .uninstall,
]
/// `settings set` takes a name and a value.
private let kSetArgumentCount = 2

internal func parse(_ arguments: [String]) throws(UsageError) -> Parsed {
  let json = arguments.contains("--json")
  var rest = arguments.filter { $0 != "--json" }
  guard !rest.isEmpty else { throw .missingCommand }
  let name = rest.removeFirst()
  let command: Command
  switch name {
  case "help", "--help", "-h":
    return .help

  case "start":
    command = try parseStart(&rest)

  case "plan":
    guard !rest.isEmpty else { throw .missingValue("plan") }
    command = .plan(source: rest.removeFirst())

  case "settings":
    command = try parseSettings(&rest)

  case _ where kRefusedCommands.contains(name):
    throw .refusedCommand(name)

  default:
    guard let bare = kBareCommands[name] else { throw .unknownCommand(name) }
    command = bare
  }
  if let extra = rest.first { throw .unexpected(extra) }
  return .run(command, json: json)
}

private func parseStart(_ rest: inout [String]) throws(UsageError) -> Command {
  var minutes = Rules.defaultSectionMinutes
  var label: String?
  while let option = rest.first, option.hasPrefix("--") {
    rest.removeFirst()
    guard !rest.isEmpty else { throw .missingValue(option) }
    let value = rest.removeFirst()
    switch option {
    case "--minutes":
      minutes = try number(value)

    case "--label":
      label = value

    default:
      throw .unexpected(option)
    }
  }
  guard let label else { throw .missingLabel }
  return .request(.start(minutes: minutes, label: label))
}

private func parseSettings(_ rest: inout [String]) throws(UsageError) -> Command {
  guard let action = rest.first else {
    return .request(.settings)
  }
  rest.removeFirst()
  switch action {
  case "set-password":
    return .setPassword

  case "set-alerts":
    return .setAlerts

  case "set-journal":
    return .setJournal

  case "set-meeting-patterns":
    let patterns = rest
    rest = []
    return .setMeetingPatterns(patterns)

  case "set-busy-accounts":
    let accounts = rest
    rest = []
    return .setBusyAccounts(accounts)

  case "set":
    guard rest.count >= kSetArgumentCount else { throw .missingValue("settings set") }
    let name = rest.removeFirst()
    return .setSetting(name: name, value: try number(rest.removeFirst()))

  default:
    throw .unexpected(action)
  }
}

private func number(_ value: String) throws(UsageError) -> Int {
  guard let parsed = Int(value) else { throw .notANumber(value) }
  return parsed
}
