/// A service the break lock can also search, such as Jira.
public protocol SearchableTaskSourceConfig: TaskSourceConfig {
  /// Intentions matching `text`, at most `Display.maxPicks`.
  func search(_ text: String, http: some HTTPClient) async throws(TaskSourceError) -> [String]
}
