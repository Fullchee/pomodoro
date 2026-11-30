import PomodoroCore

internal enum Command: Equatable {
  case plan(source: String)
  /// A command the daemon answers as typed, with nothing to read or prompt for.
  case request(DaemonRequest)
  case setAlerts
  case setJournal
  case setPassword
  case setSetting(name: String, value: Int)
  case uninstall
}
