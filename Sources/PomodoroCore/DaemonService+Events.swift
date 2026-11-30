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
      journal(event, autoStarted: autoStarted, in: &state)
    }
    saveTimeline(state)
    saveJournal(state)
  }

  /// Monotonic instants become wall-clock ones for the Journal, measured back from now.
  private func wall(_ instant: MonotonicInstant) -> Date {
    let offset = Double((instant - clock.now).nanoseconds) / Double(TimeUnits.nanosecondsPerSecond)
    return host.wallClock.addingTimeInterval(offset)
  }

  private func journal(_ event: TimelineEvent, autoStarted: Bool, in state: inout State) {
    switch event {
    case .sectionStarted(let label, let minutes, let at):
      let breakLength = state.timeline.breakLength(afterSectionMinutes: minutes)
      state.journal.sectionStarted(
        label: label,
        minutes: minutes,
        breakMinutes: Display.wholeSeconds(breakLength) / TimeUnits.secondsPerMinute,
        autoStarted: autoStarted,
        at: wall(at)
      )

    case .sectionExtended(_, let minutes, _):
      let breakLength = state.timeline.breakLength(afterSectionMinutes: minutes)
      state.journal.openSectionExtended(
        minutes: minutes,
        breakMinutes: Display.wholeSeconds(breakLength) / TimeUnits.secondsPerMinute
      )

    case .sectionEnded(_, let outcome, let at):
      state.journal.sectionEnded(outcome: outcome, at: wall(at))

    case .autoStartReplaced(_, let at):
      state.journal.openSectionReplaced(at: wall(at))

    case .callHoldStarted(let label, let at):
      let call = freshActivity(state)?.report.call
      let apps = call?.micApps.map { $0.isEmpty ? "none" : $0.joined(separator: ", ") } ?? "unknown"
      let camera = call?.cameraInUse == true ? ", camera on" : ""
      state.journal.log("call-hold", detail: "\(label). Mic apps: \(apps)\(camera)", at: wall(at))

    case .callHoldEnded(let capReached, let at):
      state.journal.log("call-hold-ended", detail: capReached ? "cap reached" : "call ended", at: wall(at))

    case .breakStarted(let length, let at):
      let minutes = Display.wholeSeconds(length) / TimeUnits.secondsPerMinute
      state.journal.log("break", detail: "\(minutes) min", at: wall(at))

    case .intentionSet(let intention, let at):
      state.journal.log("intention", detail: intention, at: wall(at))

    case .relabeled(let from, let to, let at):
      state.journal.relabelOpenSection(to)
      state.journal.log("relabeled", detail: "\(from) → \(to)", at: wall(at))

    case .reviewed(let label, let review, let at):
      state.journal.log("review", detail: "\(review.rawValue): \(label)", at: wall(at))

    case .breakEnded:
      break
    }
  }
}
