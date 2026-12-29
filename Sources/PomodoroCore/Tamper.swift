import CryptoKit
import Foundation
import SQLite3
import Synchronization

/// Tamper events the daemon detects itself.
///
/// Triggers 2, 3 and 9 also reach the holder as missed healthchecks pings.
public enum Tamper: Codable, Equatable, Sendable {
  case appGoneDuringBreak
  case appRemoved(path: String)
  case clockChanged(seconds: Int)
  case configLost
  case helperRemoved(path: String)
  case lockEscaped(reason: String)
  case networkBlocked(failedPings: Int)
  case restartDuringBreak
  case selfTestFailed([String])
  case timeZoneChanged(from: String, to: String)
  case wrongPassword(times: Int)

  /// Row numbers in the spec's tamper table.
  private enum TriggerNumber: Int {
    case appGoneDuringBreak = 1
    case appRemoved = 3
    case clockChanged = 4
    case configLost = 10
    case helperRemoved = 2
    case lockEscaped = 6
    case networkBlocked = 9
    case restartDuringBreak = 5
    case selfTestFailed = 7
    case wrongPassword = 8
  }

  /// The trigger number in the spec's tamper table.
  public var trigger: Int {
    switch self {
    case .appGoneDuringBreak:
      TriggerNumber.appGoneDuringBreak.rawValue

    case .helperRemoved:
      TriggerNumber.helperRemoved.rawValue

    case .appRemoved:
      TriggerNumber.appRemoved.rawValue

    case .clockChanged, .timeZoneChanged:
      TriggerNumber.clockChanged.rawValue

    case .restartDuringBreak:
      TriggerNumber.restartDuringBreak.rawValue

    case .lockEscaped:
      TriggerNumber.lockEscaped.rawValue

    case .selfTestFailed:
      TriggerNumber.selfTestFailed.rawValue

    case .wrongPassword:
      TriggerNumber.wrongPassword.rawValue

    case .networkBlocked:
      TriggerNumber.networkBlocked.rawValue

    case .configLost:
      TriggerNumber.configLost.rawValue
    }
  }

  /// The Journal event type is `tamper-<slug>`.
  public var slug: String {
    switch self {
    case .appGoneDuringBreak:
      "app-killed"

    case .helperRemoved:
      "helper-removed"

    case .appRemoved:
      "app-removed"

    case .clockChanged:
      "clock-changed"

    case .timeZoneChanged:
      "time-zone-changed"

    case .restartDuringBreak:
      "restart-during-break"

    case .lockEscaped:
      "lock-escaped"

    case .selfTestFailed:
      "self-test-failed"

    case .wrongPassword:
      "wrong-password"

    case .networkBlocked:
      "network-blocked"

    case .configLost:
      "config-lost"
    }
  }

  /// One line for the log and the holder's push.
  public var summary: String {
    switch self {
    case .appGoneDuringBreak:
      "The lock app quit or was killed during a break."

    case .helperRemoved(let path):
      "A Pomodoro helper file was removed: \(path)."

    case .appRemoved(let path):
      "The Pomodoro app was removed: \(path)."

    case .clockChanged(let seconds):
      "The clock was moved by \(seconds) s."

    case .timeZoneChanged(let from, let to):
      "The time zone changed from \(from) to \(to)."

    case .restartDuringBreak:
      "The Mac restarted or shut down during a break."

    case .lockEscaped(let reason):
      "The lock was escaped: \(reason)."

    case .selfTestFailed(let failures):
      "The lock check found a problem: \(failures.joined(separator: "; "))."

    case .wrongPassword(let times):
      "Wrong settings password \(times) times in a row."

    case .networkBlocked(let failed):
      "\(failed) healthchecks pings didn't go through while the Mac was online."

    case .configLost:
      "The settings file is missing or unreadable after a password was set; settings are locked."
    }
  }
}
