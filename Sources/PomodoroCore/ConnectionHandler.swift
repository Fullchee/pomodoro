internal import Foundation
import Synchronization

internal final class ConnectionHandler: NSObject, DaemonXPCProtocol, Sendable {
  private let service: DaemonService

  private let connection: DaemonService.ConnectionID

  private let isLockApp: Bool

  internal init(service: DaemonService, connection: DaemonService.ConnectionID, isLockApp: Bool) {
    self.service = service
    self.connection = connection
    self.isLockApp = isLockApp
  }

  internal static func response(
    to data: Data, service: DaemonService, connection: DaemonService.ConnectionID, isLockApp: Bool
  ) -> DaemonResponse {
    let request: DaemonRequest
    do {
      request = try JSONDecoder().decode(DaemonRequest.self, from: data)
    } catch {
      return .failure(.badRequest(String(describing: error)))
    }
    if case .attachApp = request, !isLockApp {
      return .failure(.notLockApp)
    }
    return service.handle(request, from: connection)
  }

  internal func handle(_ request: Data, reply: @Sendable (Data) -> Void) {
    reply(
      DaemonXPC.encode(Self.response(to: request, service: service, connection: connection, isLockApp: isLockApp))
    )
  }

  deinit {
    // Holds only references the service and XPC own.
  }
}
