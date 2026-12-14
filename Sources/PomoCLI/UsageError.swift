import PomodoroCore

internal enum UsageError: Error, Equatable, CustomStringConvertible {
  case missingCommand
  /// Every work session needs a label.
  case missingLabel
  case missingValue(String)
  case notANumber(String)
  /// `skip`, `stop` and `pause` don't exist on purpose.
  case refusedCommand(String)
  case unexpected(String)
  case unknownCommand(String)

  internal var description: String {
    switch self {
    case .missingCommand:
      "Missing a command."

    case .missingLabel:
      "start needs --label: what the session is for."

    case .unknownCommand(let name):
      "Unknown command: \(name)."

    case .refusedCommand(let name):
      "pomo has no `\(name)`. `pomo extend` adds \(Rules.extensionMinutes) min a few times a work day; "
        + "otherwise re-plan after the break."

    case .unexpected(let argument):
      "Unexpected argument: \(argument)."

    case .missingValue(let option):
      "\(option) needs a value."

    case .notANumber(let value):
      "\(value) is not a whole number."
    }
  }
}
