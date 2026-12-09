/// Why the break lock can't list your Jira tickets.
public enum TaskSourceError: Error, Equatable, Sendable, CustomStringConvertible {
  case invalidConfig(String)
  case offline
  case refused(status: Int)
  case unreadable

  private static let unauthorized = 401
  private static let forbidden = 403

  /// A message saying what went wrong and what to do.
  public var description: String {
    switch self {
    case .invalidConfig(let reason):
      reason

    case .offline:
      "Jira did not answer. Check the network."

    case .refused(let status) where [Self.unauthorized, Self.forbidden].contains(status):
      "Jira refused the email or API token. Run Connect Jira again."

    case .refused(let status):
      "Jira answered with HTTP \(status)."

    case .unreadable:
      "Jira's answer was not a list of issues."
    }
  }
}
