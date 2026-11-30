import Foundation
import Synchronization

extension DaemonService {
  /// Logs every event; the first of a burst also adds the penalty and pushes to the holder.
  internal func tamper(_ found: Tamper, in state: inout State) {
    log(.tamper(found))
    let now = clock.now
    let counted = state.lastCounted[found.trigger].map { now - $0 >= Self.tamperBurst } ?? true
    if counted {
      state.lastCounted[found.trigger] = now
      state.timeline.addTamperPenalty()
      saveTimeline(state)
      state.outbox.append(
        .push(
          title: "Pomodoro tamper \(found.trigger)",
          message: "\(found.summary) Next break: +\(state.timeline.penaltyMinutes) min."
        )
      )
      state.journal.log("tamper-\(found.slug)", detail: found.summary, at: host.wallClock)
      saveJournal(state)
    }
    do {
      try tamperLog?.append(
        TamperRecord(
          at: host.wallClock,
          trigger: found.trigger,
          detail: found.summary,
          counted: counted,
          penaltyMinutes: state.timeline.penaltyMinutes
        )
      )
    } catch {
      log(.storeFailed("tamper not logged: \(error)"))
    }
  }
}
