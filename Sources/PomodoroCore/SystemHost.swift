public import Foundation
import Network
import Synchronization
import SystemConfiguration

/// Reads the real Mac's state for the daemon.
public final class SystemHost: HostState {
  private let monitor = NWPathMonitor()
  private let isOnline = Mutex(true)

  /// The current wall-clock time.
  public var wallClock: Date { Date() }

  /// `/etc/localtime` points at the zone file; reading it each time sees changes `TimeZone.current` caches.
  public var timeZone: String {
    let target = (try? FileManager.default.destinationOfSymbolicLink(atPath: "/etc/localtime")) ?? "unknown"
    return target.components(separatedBy: "zoneinfo/").last ?? target
  }

  /// Whether the network path is up.
  public var online: Bool { isOnline.withLock { $0 } }

  /// The console user is `loginwindow`, or none, while nobody is logged in.
  public var userLoggedIn: Bool {
    guard let user = SCDynamicStoreCopyConsoleUser(nil, nil, nil) as String? else {
      return false
    }
    return user != "loginwindow"
  }

  /// Creates a host and starts watching the network.
  public init() {
    monitor.pathUpdateHandler = { [weak self] path in
      self?.isOnline.withLock { $0 = path.status == .satisfied }
    }
    monitor.start(queue: DispatchQueue(label: "local.pomodoro.network"))
  }

  /// Whether a file exists at the given path.
  public func fileExists(_ path: String) -> Bool {
    FileManager.default.fileExists(atPath: path)
  }

  deinit {
    monitor.cancel()
  }
}
