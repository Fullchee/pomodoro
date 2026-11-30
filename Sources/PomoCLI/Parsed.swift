import PomodoroCore

internal enum Parsed: Equatable {
  case help
  case run(Command, json: Bool)
}
