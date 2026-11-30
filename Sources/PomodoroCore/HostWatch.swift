internal import Foundation
import Network
import Synchronization
import SystemConfiguration

/// Triggers 2, 3 and 4 as the daemon sees them each tick: installed files vanishing and the clock moving.
internal struct HostWatch {
  private struct Reading {
    var at: MonotonicInstant
    var wall: Date
    var zone: String
  }

  /// Normal NTP corrections stay well under this.
  internal static let clockTolerance = Duration.minutes(clockToleranceMinutes)
  internal static let helperFiles = [
    "/Library/PrivilegedHelperTools/pomodorod",
    "/Library/LaunchDaemons/local.pomodoro.daemon.plist",
    "/Library/LaunchAgents/local.pomodoro.app.plist",
  ]
  internal static let appFiles = [LockApp.executablePath]
  private static let clockToleranceMinutes = 2

  private var last: Reading?
  /// Reported once each until the file comes back.
  private var missing: Set<String> = []

  internal mutating func check(_ host: any HostState, at now: MonotonicInstant) -> [Tamper] {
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
    last = Reading(at: now, wall: wall, zone: zone)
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
