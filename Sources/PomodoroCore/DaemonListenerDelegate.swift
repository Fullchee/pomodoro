public import Foundation
import Synchronization

/// Accepts XPC connections for `pomodorod` and gives each one an id, so the service can tell the app's apart.
public final class DaemonListenerDelegate: NSObject, NSXPCListenerDelegate, Sendable {
  private let service: DaemonService
  private let lastID = Mutex(0)
  private let isLockApp: @Sendable (pid_t) -> Bool

  /// Creates a delegate for the service, with a check for whether a process is the lock app.
  @preconcurrency
  public init(service: DaemonService, isLockApp: @escaping @Sendable (pid_t) -> Bool = LockApp.isInstalledApp) {
    self.service = service
    self.isLockApp = isLockApp
  }

  /// Accepts a connection, gives it the next id and routes its requests to the service.
  public func listener(_: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
    let id = lastID.withLock { last in
      last += 1
      return last
    }
    connection.exportedInterface = DaemonXPC.interface()
    connection.exportedObject = ConnectionHandler(
      service: service,
      connection: id,
      isLockApp: isLockApp(connection.processIdentifier)
    )
    connection.invalidationHandler = { [service] in service.disconnected(id) }
    connection.resume()
    return true
  }

  deinit {
    // Holds only references the service and XPC own.
  }
}
