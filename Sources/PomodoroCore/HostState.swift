public import Foundation
import Network
import Synchronization
import SystemConfiguration

/// What the daemon watches on the Mac for tampering.
///
/// A fake in tests.
public protocol HostState: Sendable {
  /// The wall clock, only to stamp events and to spot it being moved.
  var wallClock: Date { get }
  var timeZone: String { get }
  /// A network path exists, so a failed ping means something blocked it.
  var online: Bool { get }
  /// Someone is logged in at the console. At the login window no lock app can run, so its absence isn't tampering.
  var userLoggedIn: Bool { get }

  func fileExists(_ path: String) -> Bool
}
