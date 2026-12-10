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

  /// The issue key a label starts with, such as `DEV-12` in "DEV-12 Fix login", or nil when it starts with none.
  ///
  /// Only the start counts: a picked ticket types its key first, and mid-label words like "UTF-8" look like keys.
  public static func key(startingLabel label: String) -> String? {
    label.prefixMatch(of: /[A-Z][A-Z0-9_]+-[1-9][0-9]*\b/).map { String($0.output) }
  }
}
