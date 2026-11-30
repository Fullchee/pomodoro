public import Foundation
import Synchronization

/// Carries encoded requests to the daemon.
///
/// XPC in the app and CLI, in-process in tests.
public protocol DaemonTransport: Sendable {
  func send(_ request: Data) async throws -> Data
}
