import PomodoroCore

enum Command: Equatable {
  case status
  case start(minutes: Int, label: String?)
  case plan(source: String)
  case done
  case settings
  case setSetting(name: String, value: Int)
  case setPassword
  case setAlerts
  case setJournal
  case context
  case uninstall
}

enum Parsed: Equatable {
  case help
  case run(Command, json: Bool)
}

enum UsageError: Error, Equatable, CustomStringConvertible {
  case missingCommand
  case unknownCommand(String)
  /// `extend`, `skip`, `stop` and `pause` don't exist on purpose.
  case refusedCommand(String)
  case unexpected(String)
  case missingValue(String)
  case notANumber(String)

  var description: String {
    switch self {
    case .missingCommand: "Missing a command."
    case .unknownCommand(let name): "Unknown command: \(name)."
    case .refusedCommand(let name):
      "pomo has no `\(name)`: no command adds time to a section or ends a break. Re-plan after the break."
    case .unexpected(let argument): "Unexpected argument: \(argument)."
    case .missingValue(let option): "\(option) needs a value."
    case .notANumber(let value): "\(value) is not a whole number."
    }
  }
}

private let refusedCommands: Set<String> = ["extend", "skip", "stop", "pause"]

func parse(_ arguments: [String]) throws(UsageError) -> Parsed {
  let json = arguments.contains("--json")
  var rest = arguments.filter { $0 != "--json" }
  guard !rest.isEmpty else { throw .missingCommand }
  let name = rest.removeFirst()
  let command: Command
  switch name {
  case "help", "--help", "-h": return .help
  case "status": command = .status
  case "context": command = .context
  case "done": command = .done
  case "uninstall": command = .uninstall
  case "start": command = try parseStart(&rest)
  case "plan":
    guard !rest.isEmpty else { throw .missingValue("plan") }
    command = .plan(source: rest.removeFirst())
  case "settings": command = try parseSettings(&rest)
  case _ where refusedCommands.contains(name): throw .refusedCommand(name)
  default: throw .unknownCommand(name)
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
    case "--minutes": minutes = try number(value)
    case "--label": label = value
    default: throw .unexpected(option)
    }
  }
  return .start(minutes: minutes, label: label)
}

private func parseSettings(_ rest: inout [String]) throws(UsageError) -> Command {
  guard let action = rest.first else { return .settings }
  rest.removeFirst()
  switch action {
  case "set-password":
    return .setPassword
  case "set-alerts":
    return .setAlerts
  case "set-journal":
    return .setJournal
  case "set":
    guard rest.count >= 2 else { throw .missingValue("settings set") }
    let name = rest.removeFirst()
    return .setSetting(name: name, value: try number(rest.removeFirst()))
  default:
    throw .unexpected(action)
  }
}

private func number(_ value: String) throws(UsageError) -> Int {
  guard let number = Int(value) else { throw .notANumber(value) }
  return number
}
