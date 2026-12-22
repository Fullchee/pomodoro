import Foundation
import Synchronization

extension DaemonService {
  internal static func openTamperLog(in directory: URL, log: (DaemonLogEntry) -> Void) -> TamperLog? {
    do {
      return try TamperLog(url: directory.appending(path: TamperLog.fileName))
    } catch {
      log(.storeFailed("tamper log unavailable: \(error)"))
      return nil
    }
  }

  /// Logs every event; the first of a burst also pushes to the holder.
  internal func tamper(_ found: Tamper, at moment: Moment, in state: inout State) {
    log(.tamper(found))
    let counted = state.alerts.count(found, at: moment.now)
    if counted {
      state.journal.log("tamper-\(found.slug)", detail: found.summary, at: moment.wall)
    }
    do {
      try tamperLog?.append(
        TamperRecord(
          at: moment.wall,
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
