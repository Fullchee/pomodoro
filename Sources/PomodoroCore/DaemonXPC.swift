import Foundation
import Synchronization

/// The daemon's XPC surface: one method carrying a JSON-encoded `DaemonRequest` and `DaemonResponse`,
/// so the Codable types stay the contract and tests can swap the transport.
@objc public protocol DaemonXPCProtocol {
  func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void)
}

public enum DaemonXPC {
  /// Registered under `MachServices` in the daemon's launchd plist.
  public static let machServiceName = "local.pomodoro.daemon"

  static func interface() -> NSXPCInterface {
    NSXPCInterface(with: DaemonXPCProtocol.self)
  }

  static func encode(_ value: some Encodable) -> Data {
    // Every request and response type is plain Codable data, so encoding can't fail.
    try! JSONEncoder().encode(value)
  }
}

/// Accepts XPC connections for `pomodorod` and gives each one an id, so the service can tell the app's apart.
public final class DaemonListenerDelegate: NSObject, NSXPCListenerDelegate, Sendable {
  private let service: DaemonService
  private let lastID = Mutex(0)

  public init(service: DaemonService) {
    self.service = service
  }

  public func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
    let id = lastID.withLock {
      $0 += 1
      return $0
    }
    connection.exportedInterface = DaemonXPC.interface()
    connection.exportedObject = ConnectionHandler(service: service, connection: id)
    connection.invalidationHandler = { [service] in service.disconnected(id) }
    connection.resume()
    return true
  }
}

final class ConnectionHandler: NSObject, DaemonXPCProtocol, Sendable {
  private let service: DaemonService
  private let connection: DaemonService.ConnectionID

  init(service: DaemonService, connection: DaemonService.ConnectionID) {
    self.service = service
    self.connection = connection
  }

  func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void) {
    reply(DaemonXPC.encode(Self.response(to: request, service: service, connection: connection)))
  }

  static func response(to data: Data, service: DaemonService, connection: DaemonService.ConnectionID)
    -> DaemonResponse
  {
    do {
      return service.handle(try JSONDecoder().decode(DaemonRequest.self, from: data), from: connection)
    } catch {
      return .failure(.badRequest(String(describing: error)))
    }
  }
}

/// Carries encoded requests to the daemon. XPC in the app and CLI, in-process in tests.
public protocol DaemonTransport: Sendable {
  func send(_ request: Data) async throws -> Data
}

public final class XPCTransport: DaemonTransport, @unchecked Sendable {
  // NSXPCConnection is thread-safe but not marked Sendable.
  private let connection: NSXPCConnection

  /// The installed daemon. `.privileged` reaches a Mach service in the system domain.
  public static func daemon() -> XPCTransport {
    XPCTransport(NSXPCConnection(machServiceName: DaemonXPC.machServiceName, options: .privileged))
  }

  public init(_ connection: NSXPCConnection) {
    connection.remoteObjectInterface = DaemonXPC.interface()
    connection.resume()
    self.connection = connection
  }

  deinit {
    connection.invalidate()
  }

  public func send(_ request: Data) async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
      let pending = Mutex<CheckedContinuation<Data, any Error>?>(continuation)
      let finish: @Sendable (Result<Data, any Error>) -> Void = { result in
        pending.withLock { $0.take() }?.resume(with: result)
      }
      let proxy = connection.remoteObjectProxyWithErrorHandler { finish(.failure($0)) }
      (proxy as! DaemonXPCProtocol).handle(request) { finish(.success($0)) }
    }
  }
}

/// The fake transport: calls the service directly, still through the JSON encoding XPC carries.
public struct InProcessTransport: DaemonTransport {
  private let service: DaemonService
  private let connection: DaemonService.ConnectionID

  public init(service: DaemonService, connection: DaemonService.ConnectionID = 1) {
    self.service = service
    self.connection = connection
  }

  public func send(_ request: Data) async throws -> Data {
    DaemonXPC.encode(ConnectionHandler.response(to: request, service: service, connection: connection))
  }
}

public struct DaemonClient: Sendable {
  private let transport: any DaemonTransport

  public init(transport: any DaemonTransport) {
    self.transport = transport
  }

  public func send(_ request: DaemonRequest) async -> DaemonResponse {
    do {
      let reply = try await transport.send(DaemonXPC.encode(request))
      return try JSONDecoder().decode(DaemonResponse.self, from: reply)
    } catch {
      return .failure(.unreachable(error.localizedDescription))
    }
  }
}
