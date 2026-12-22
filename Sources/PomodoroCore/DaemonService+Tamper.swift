import Foundation
import Synchronization

extension DaemonService {
  /// Logs every event; the first of a burst also pushes to the holder.
  internal func tamper(_ found: Tamper, in state: inout State) {
    log(.tamper(found))
    let counted = state.alerts.count(found, at: clock.now)
    if counted {
      state.journal.log("tamper-\(found.slug)", detail: found.summary, at: host.wallClock)
    }
    do {
      try tamperLog?.append(
        TamperRecord(
          at: host.wallClock,
          trigger: found.trigger,
          detail: found.summary,
          counted: counted
        )
      )
    } catch {
      log(.storeFailed("tamper not logged: \(error)"))
    }
  }
}
