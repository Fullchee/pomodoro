import Foundation
import PomodoroCore
import Synchronization
import Testing

internal final class LogRecorder: Sendable {
  private let entries = Mutex<[DaemonLogEntry]>([])

  internal var all: [DaemonLogEntry] { entries.withLock { $0 } }
  /// The entries about a call that failed: an alert not delivered, or a Journal call.
  internal var failedCalls: [DaemonLogEntry] {
    all.filter { entry in
      switch entry {
      case .deliveryFailed, .journalFailed, .journalRefused:
        true

      default:
        false
      }
    }
  }
  internal var tampers: [Tamper] {
    all.compactMap { entry in
      if case .tamper(let tamper) = entry { tamper } else { nil }
    }
  }

  internal func record(_ entry: DaemonLogEntry) {
    entries.withLock { $0.append(entry) }
  }

  deinit {
    // Nothing to release: the recorder only holds in-memory entries.
  }
}
