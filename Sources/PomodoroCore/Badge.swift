/// The Intention badge's content.
public struct Badge: Equatable, Sendable {
  /// The Work session's label, which may start with a Jira ticket key.
  public let label: String
  /// Minutes left, then the label.
  public let text: String
  /// The Stop note from the Work session before, for the tooltip.
  public let stopNote: String?
}
