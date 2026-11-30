public import Foundation

/// Sends requests with `URLSession`, timing out after 15 seconds.
public struct URLSessionHTTPClient: HTTPClient {
  private static let timeoutSeconds: TimeInterval = 15

  /// Creates a client on the shared session.
  public init() {
    // Every request goes through the shared session.
  }

  /// Sends a request and returns its status and body.
  public func send(_ request: URLRequest) async throws -> HTTPResponse {
    var request = request
    request.timeoutInterval = Self.timeoutSeconds
    let (body, response) = try await URLSession.shared.data(for: request)
    return HTTPResponse(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: body)
  }
}
