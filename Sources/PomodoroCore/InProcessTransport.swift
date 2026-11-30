public import Foundation
import Synchronization

/// The fake transport: calls the service directly, still through the JSON encoding XPC carries.
public struct InProcessTransport: DaemonTransport {
  private let service: DaemonService
  private let connection: DaemonService.ConnectionID
  private let isLockApp: Bool

  /// Creates a transport that calls the service as the given connection.
  public init(service: DaemonService, connection: DaemonService.ConnectionID = 1, isLockApp: Bool = true) {
    self.service = service
    self.connection = connection
    self.isLockApp = isLockApp
  }

  /// Sends an encoded request to the service and returns the encoded answer.
  public func send(_ request: Data) -> Data {
    DaemonXPC.encode(
      ConnectionHandler.response(to: request, service: service, connection: connection, isLockApp: isLockApp)
    )
  }
}
