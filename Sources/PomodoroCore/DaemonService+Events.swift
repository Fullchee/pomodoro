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

  /// A hold during a call names the apps on the mic; a Meeting hold with no call has only the section's label.
  private func holdDetail(_ label: String, reason: HoldReason, in state: State) -> String {
    let call = freshActivity(state)?.report.call
    guard reason == .call || call?.isCall == true else {
      return label
    }
    let apps = call?.micAppsText ?? "unknown"
    let camera = call?.cameraInUse == true ? ", camera on" : ""
    return "\(label). Mic apps: \(apps)\(camera)"
  }

  private func journal(_ event: TimelineEvent, autoStarted: Bool, in state: inout State) {
    switch event {
    case .sectionStarted(let label, let minutes, let at):
      state.journal.sectionStarted(
        label: label,
        minutes: minutes,
        breakMinutes: Rules.breakMinutes,
        autoStarted: autoStarted,
        at: wall(at)
      )

    case .sectionExtended(_, let minutes, _):
      state.journal.openSectionExtended(minutes: minutes, breakMinutes: Rules.breakMinutes)

    case .sectionEnded(_, let outcome, let at):
      state.journal.sectionEnded(outcome: outcome, at: wall(at))

    case .autoStartReplaced(_, let at):
      state.journal.openSectionReplaced(at: wall(at))

    case .callHoldStarted(let label, let reason, let at):
      state.journal.log("\(reason.rawValue)-hold", detail: holdDetail(label, reason: reason, in: state), at: wall(at))

    case .callHoldEnded(let reason, let capReached, let at):
      let ended = capReached ? "cap reached" : "\(reason.rawValue) ended"
      state.journal.log("\(reason.rawValue)-hold-ended", detail: ended, at: wall(at))

    case .breakStarted, .breakExtended, .breakEnded:
      journalBreak(event, in: &state)

    case .intentionSet(let intention, let at):
      state.journal.log("intention", detail: intention, at: wall(at))

    case .relabeled(let from, let to, let at):
      state.journal.relabelOpenSection(to)
      state.journal.log("relabeled", detail: "\(from) → \(to)", at: wall(at))

    case .reviewed(let label, let review, let at):
      state.journal.log("review", detail: "\(review.rawValue): \(label)", at: wall(at))
    }
  }

  private func journalBreak(_ event: TimelineEvent, in state: inout State) {
    switch event {
    case .breakStarted(let length, let at):
      state.journal.log("break", detail: "\(Display.wholeMinutes(length)) min", at: wall(at))

    case .breakExtended(let minutes, let at):
      state.journal.log("break-extended", detail: "+\(minutes) min", at: wall(at))

    default:
      // The next section's start marks the break's end.
      break
    }
  }
}
