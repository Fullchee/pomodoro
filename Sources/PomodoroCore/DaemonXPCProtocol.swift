public import Foundation
import Synchronization

/// The daemon's XPC surface: one method carrying a JSON-encoded `DaemonRequest` and `DaemonResponse`,
/// so the Codable types stay the contract and tests can swap the transport.
@objc
public protocol DaemonXPCProtocol {
  /// Handles one JSON-encoded `DaemonRequest` and replies with a JSON-encoded `DaemonResponse`.
  func handle(_ request: Data, reply: @escaping @Sendable (Data) -> Void)
}
