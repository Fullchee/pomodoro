import PomodoroCore

/// A list the break lock can also search, such as Jira.
@MainActor
internal protocol SearchablePickSource: PickSource {
  /// Intentions matching `text`, at most `Display.maxPicks`.
  func search(_ text: String) async throws(TaskSourceError) -> [String]
}
