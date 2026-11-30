import Foundation
import Synchronization

/// The daemon's XPC service name and the JSON encoding its messages use.
public enum DaemonXPC {
  /// Registered under `MachServices` in the daemon's launchd plist.
  public static let machServiceName = "local.pomodoro.daemon"

  internal static func interface() -> NSXPCInterface {
    NSXPCInterface(with: (any DaemonXPCProtocol).self)
  }

  internal static func encode(_ value: some Encodable) -> Data {
    do {
      return try JSONEncoder().encode(value)
    } catch {
      preconditionFailure("Every request and response type is plain Codable data, so encoding can't fail: \(error)")
    }
  }
}
