public import Foundation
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
    NSXPCInterface(with: (any DaemonXPCProtocol).self)
  }

  static func encode(_ value: some Encodable) -> Data {
    // Every request and response type is plain Codable data, so encoding can't fail.
    try! JSONEncoder().encode(value)
  }
}

/// Only the installed lock app may attach. Its binary is root-owned, so another process can't pose as it
/// to keep the daemon from noticing that the real app is gone.
public enum LockApp {
  public static let executablePath = "/Applications/Pomodoro.app/Contents/MacOS/Pomodoro"

  /// The executable behind a process id, or nil when the process is gone.
  public static func executable(of pid: pid_t) -> String? {
    var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
    // proc_pidpath writes at most buffer.count bytes into the buffer it is given.
    guard unsafe proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
    return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
  }

  public static func isInstalledApp(_ pid: pid_t) -> Bool {
    executable(of: pid) == executablePath
  }
}

/// Accepts XPC connections for `pomodorod` and gives each one an id, so the service can tell the app's apart.
public final class DaemonListenerDelegate: NSObject, NSXPCListenerDelegate, Sendable {
  private let service: DaemonService
  private let lastID = Mutex(0)
  private let isLockApp: @Sendable (pid_t) -> Bool

  public init(service: DaemonService, isLockApp: @escaping @Sendable (pid_t) -> Bool = LockApp.isInstalledApp) {
    self.service = service
    self.isLockApp = isLockApp
  }

  public func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
    let id = lastID.withLock {
      $0 += 1
      return $0
    }
    connection.exportedInterface = DaemonXPC.interface()
    connection.exportedObject = ConnectionHandler(
      service: service, connection: id, isLockApp: isLockApp(connection.processIdentifier))
    connection.invalidationHandler = { [service] in service.disconnected(id) }
    connection.resume()
    return true
  }
}

final class ConnectionHandler: NSObject, DaemonXPCProtocol, Sendable {
  private let service: DaemonService
  private let connection: DaemonService.ConnectionID
  private let isLockApp: Bool

  init(service: DaemonService, connection: DaemonService.ConnectionID, isLockApp: Bool) {
    self.service = service
    self.connection = connection
    self.isLockApp = isLockApp
  }

  func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void) {
    reply(
      DaemonXPC.encode(Self.response(to: request, service: service, connection: connection, isLockApp: isLockApp)))
  }

  static func response(
    to data: Data, service: DaemonService, connection: DaemonService.ConnectionID, isLockApp: Bool
  ) -> DaemonResponse {
    let request: DaemonRequest
    do {
      request = try JSONDecoder().decode(DaemonRequest.self, from: data)
    } catch {
      return .failure(.badRequest(String(describing: error)))
    }
    if case .attachApp = request, !isLockApp { return .failure(.notLockApp) }
    return service.handle(request, from: connection)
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
      (proxy as! any DaemonXPCProtocol).handle(request) { finish(.success($0)) }
    }
  }
}

/// The fake transport: calls the service directly, still through the JSON encoding XPC carries.
public struct InProcessTransport: DaemonTransport {
  private let service: DaemonService
  private let connection: DaemonService.ConnectionID
  private let isLockApp: Bool

  public init(service: DaemonService, connection: DaemonService.ConnectionID = 1, isLockApp: Bool = true) {
    self.service = service
    self.connection = connection
    self.isLockApp = isLockApp
  }

  public func send(_ request: Data) async throws -> Data {
    DaemonXPC.encode(
      ConnectionHandler.response(to: request, service: service, connection: connection, isLockApp: isLockApp))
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
