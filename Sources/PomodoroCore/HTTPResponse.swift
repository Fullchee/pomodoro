public import Foundation

/// An HTTP status and body.
public struct HTTPResponse: Equatable, Sendable {
  /// The server refused the request as malformed; resending it won't help.
  internal static let badRequest = 400
  /// The request clashes with the server's state.
  internal static let conflict = 409
  /// Every 2xx status means the request went through.
  internal static let successStatuses = firstSuccessStatus..<firstRedirectStatus
  private static let firstSuccessStatus = 200
  private static let firstRedirectStatus = 300

  /// The HTTP status code.
  public var status: Int
  /// The response body.
  public var body: Data

  /// Whether the status is in the 2xx range.
  public var succeeded: Bool { Self.successStatuses.contains(status) }

  /// Creates a response from a status and an optional body.
  public init(status: Int, body: Data = Data()) {
    self.status = status
    self.body = body
  }
}
