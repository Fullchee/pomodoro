/// Why the break lock can't list a service's items.
///
/// The lock shows the message under the service's name, so it doesn't repeat it.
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
      "No answer. The network may be down."

    case .refused(let status) where [Self.unauthorized, Self.forbidden].contains(status):
      "The token was refused. The menu bar takes a new one."

    case .refused(let status):
      "The service answered with HTTP \(status)."

    case .unreadable:
      "The answer was not a list of items."
    }
  }
}
