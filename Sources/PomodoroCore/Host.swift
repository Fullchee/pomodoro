public import Foundation
import Network
import Synchronization
import SystemConfiguration

/// What the daemon watches on the Mac for tampering. A fake in tests.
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

public final class SystemHost: HostState {
  private let monitor = NWPathMonitor()
  private let isOnline = Mutex(true)

  public init() {
    monitor.pathUpdateHandler = { [weak self] path in
      self?.isOnline.withLock { $0 = path.status == .satisfied }
    }
    monitor.start(queue: DispatchQueue(label: "local.pomodoro.network"))
  }

  deinit {
    monitor.cancel()
  }

  public var wallClock: Date { Date() }

  /// `/etc/localtime` points at the zone file; reading it each time sees changes `TimeZone.current` caches.
  public var timeZone: String {
    let target = (try? FileManager.default.destinationOfSymbolicLink(atPath: "/etc/localtime")) ?? "unknown"
    return target.components(separatedBy: "zoneinfo/").last ?? target
  }

  public var online: Bool { isOnline.withLock { $0 } }

  /// The console user is `loginwindow`, or none, while nobody is logged in.
  public var userLoggedIn: Bool {
    guard let user = SCDynamicStoreCopyConsoleUser(nil, nil, nil) as String? else { return false }
    return user != "loginwindow"
  }

  public func fileExists(_ path: String) -> Bool {
    FileManager.default.fileExists(atPath: path)
  }
}

/// Triggers 2, 3 and 4 as the daemon sees them each tick: installed files vanishing and the clock moving.
struct HostWatch {
  /// Normal NTP corrections stay well under this.
  static let clockTolerance = Duration.seconds(120)
  static let helperFiles = [
    "/Library/PrivilegedHelperTools/pomodorod",
    "/Library/LaunchDaemons/local.pomodoro.daemon.plist",
    "/Library/LaunchAgents/local.pomodoro.app.plist",
  ]
  static let appFiles = [LockApp.executablePath]

  private var last: (at: MonotonicInstant, wall: Date, zone: String)?
  /// Reported once each until the file comes back.
  private var missing: Set<String> = []

  mutating func check(_ host: any HostState, at now: MonotonicInstant) -> [Tamper] {
    var found: [Tamper] = []
    let wall = host.wallClock
    let zone = host.timeZone
    if let last {
      // Both clocks run through sleep, so any gap between them is the wall clock being set.
      let drift = Duration.seconds(wall.timeIntervalSince(last.wall)) - (now - last.at)
      if drift > Self.clockTolerance || drift < .zero - Self.clockTolerance {
        found.append(.clockChanged(seconds: Int(drift.components.seconds)))
      }
      if zone != last.zone { found.append(.timeZoneChanged(from: last.zone, to: zone)) }
    }
    last = (now, wall, zone)
    found += checkFiles(Self.helperFiles, host: host, tamper: Tamper.helperRemoved)
    found += checkFiles(Self.appFiles, host: host, tamper: Tamper.appRemoved)
    return found
  }

  private mutating func checkFiles(_ paths: [String], host: any HostState, tamper: (String) -> Tamper) -> [Tamper] {
    var found: [Tamper] = []
    for path in paths {
      if host.fileExists(path) {
        missing.remove(path)
      } else if missing.insert(path).inserted {
        found.append(tamper(path))
      }
    }
    return found
  }
}

/// healthchecks.io pings every 5 minutes while the app is attached, so a missing app or daemon shows as a missed ping.
struct PingSchedule {
  static let interval = Duration.seconds(5 * 60)
  /// One failure can be healthchecks itself; two in a row while online is a block.
  static let failuresForBlock = 2

  private var lastPing: MonotonicInstant?
  private var woke = false
  private var failures = 0
  private var blockReported = false

  mutating func wokeUp() {
    woke = true
  }

  mutating func due(at now: MonotonicInstant, appAttached: Bool) -> [Delivery] {
    guard appAttached else { return [] }
    var deliveries: [Delivery] = []
    if woke {
      deliveries.append(.pingStart)
      woke = false
    }
    if lastPing.map({ now - $0 >= Self.interval }) ?? true {
      lastPing = now
      deliveries.append(.ping)
    }
    return deliveries
  }

  /// Trigger 9 once per run of failures while online. Offline failures are expected, so they don't count.
  mutating func result(succeeded: Bool, online: Bool) -> Tamper? {
    if succeeded {
      failures = 0
      blockReported = false
      return nil
    }
    guard online else { return nil }
    failures += 1
    guard failures >= Self.failuresForBlock, !blockReported else { return nil }
    blockReported = true
    return .networkBlocked(failedPings: failures)
  }
}
