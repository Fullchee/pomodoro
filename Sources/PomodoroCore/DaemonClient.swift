import Foundation
import Synchronization

/// Sends requests to the daemon and decodes its answers.
public struct DaemonClient: Sendable {
  private let transport: any DaemonTransport

  /// Creates a client that talks over the given transport.
  public init(transport: any DaemonTransport) {
    self.transport = transport
  }

  /// Sends a request and returns the answer, or a failure when the daemon is unreachable.
  public func send(_ request: DaemonRequest) async -> DaemonResponse {
    do {
      let reply = try await transport.send(DaemonXPC.encode(request))
      return try JSONDecoder().decode(DaemonResponse.self, from: reply)
    } catch {
      return .failure(.unreachable(error.localizedDescription))
    }
  }
}
