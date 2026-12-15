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

  internal func record(_ events: [TimelineEvent], autoStarted: Bool, in state: inout State) {
    guard !events.isEmpty else {
      return
    }
    for event in events {
      log(.timeline(event))
      // The daemon can't draw, so a break with no app attached has no lock. Logged out, no app can run.
      if case .breakStarted = event, state.apps.isEmpty, host.userLoggedIn { tamper(.appGoneDuringBreak, in: &state) }
      state.journal.record(event, autoStarted: autoStarted, call: freshActivity(state)?.report.call, wall: wall)
    }
    saveTimeline(state)
    saveJournal(state)
  }

  /// Monotonic instants become wall-clock ones for the Journal, measured back from now.
  private func wall(_ instant: MonotonicInstant) -> Date {
    let offset = Double((instant - clock.now).nanoseconds) / Double(TimeUnits.nanosecondsPerSecond)
    return host.wallClock.addingTimeInterval(offset)
  }
}
