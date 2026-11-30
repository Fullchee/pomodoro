public import Foundation
import Synchronization

/// Sends requests to the daemon over XPC.
public final class XPCTransport: DaemonTransport, @unchecked Sendable {
  // NSXPCConnection is thread-safe but not marked Sendable.
  private let connection: NSXPCConnection

  /// Creates a transport on the given connection and resumes it.
  public init(_ connection: NSXPCConnection) {
    connection.remoteObjectInterface = DaemonXPC.interface()
    connection.resume()
    self.connection = connection
  }

  /// The installed daemon. `.privileged` reaches a Mach service in the system domain.
  public static func daemon() -> XPCTransport {
    XPCTransport(NSXPCConnection(machServiceName: DaemonXPC.machServiceName, options: .privileged))
  }

  /// Sends an encoded request and waits for the encoded answer.
  public func send(_ request: Data) async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
      let pending = Mutex<CheckedContinuation<Data, any Error>?>(continuation)
      let finish: @Sendable (Result<Data, any Error>) -> Void = { result in
        pending.withLock { $0.take() }?.resume(with: result)
      }
      let proxy = connection.remoteObjectProxyWithErrorHandler { finish(.failure($0)) }
      guard let daemon = proxy as? any DaemonXPCProtocol else {
        preconditionFailure("The remote object interface is DaemonXPCProtocol, so every proxy conforms")
      }
      daemon.handle(request) { finish(.success($0)) }
    }
  }

  deinit {
    connection.invalidate()
  }
}
