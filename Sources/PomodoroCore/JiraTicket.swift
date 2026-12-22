/// An open Jira issue assigned to you, offered as the next session's intention on the break lock.
public struct JiraTicket: Equatable, Sendable {
  /// The issue key, such as `DEV-12`.
  public var key: String
  /// The issue title.
  public var summary: String

  /// The intention a click on this ticket types: its key, then its title.
  public var intention: String { "\(key) \(summary)" }

  /// Creates a ticket from its key and title.
  public init(key: String, summary: String) {
    self.key = key
    self.summary = summary
  }
}
