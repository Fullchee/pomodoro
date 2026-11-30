public import Foundation

/// Sends a request and returns the HTTP status and body.
///
/// A fake in tests.
public protocol HTTPClient: Sendable {
  func send(_ request: URLRequest) async throws -> HTTPResponse
}
