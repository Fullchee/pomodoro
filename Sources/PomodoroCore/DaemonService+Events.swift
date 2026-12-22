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
      log(.timeline(event))
      // The daemon can't draw, so a break with no app attached has no lock. Logged out, no app can run.
      if case .breakStarted = event, state.apps.isEmpty, host.userLoggedIn {
        tamper(.appGoneDuringBreak, at: moment, in: &state)
      }
      state.journal.record(event, wall: moment.wall(at:))
      handOverStopNote(at: event, in: &state)
    }
  }

  /// A Stop note shows through the Work session after the one it was typed in.
  private func handOverStopNote(at event: TimelineEvent, in state: inout State) {
    switch event {
    case .sectionStarted:
      state.stopNote = state.pendingStopNote
      state.pendingStopNote = nil

    case .autoStartReplaced:
      // The plan takes over the auto-started run, so it shows that run's note.
      state.pendingStopNote = state.pendingStopNote ?? state.stopNote

    case .breakStarted, .sectionEnded:
      state.stopNote = nil

    default:
      break
    }
  }
}
