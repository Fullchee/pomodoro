import Foundation
import Synchronization

extension DaemonService {
  internal static func tamper(for report: AppReport) -> Tamper {
    switch report {
    case .lockEscaped(let reason):
      .lockEscaped(reason: reason)

    case .selfTestFailed(let failures):
      .selfTestFailed(failures)
    }
  }

  internal func record(_ events: [TimelineEvent], at moment: Moment, in state: inout State) {
    guard !events.isEmpty else {
      return
    }
    for event in events {
      // A call inside a Held meeting makes a Meeting hold, and its mic apps still go in the log.
      if case .callHoldStarted(_, _, let call?, _) = event { log(.callHeld(call)) }
      log(.timeline(event))
      // The daemon can't draw, so a break with no app attached has no lock. Logged out, no app can run.
      if case .breakStarted = event, state.apps.isEmpty, host.userLoggedIn {
        tamper(.appGoneDuringBreak, at: moment, in: &state)
      }
      state.journal.record(event, wall: moment.wall(at:))
    }
  }
}
