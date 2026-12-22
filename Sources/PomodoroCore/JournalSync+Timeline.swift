import Foundation

/// What the Journal hears for each Timeline event.
extension JournalSync {
  /// A hold during a call names the apps on the mic; a Meeting hold with no call has only the section's label.
  private static func holdDetail(_ label: String, reason: HoldReason, call: CallReading?) -> String {
    guard reason == .call || call?.isCall == true else {
      return label
    }
    let apps = call?.micAppsText ?? "unknown"
    let camera = call?.cameraInUse == true ? ", camera on" : ""
    return "\(label). Mic apps: \(apps)\(camera)"
  }

  /// Turns a Timeline event into what the Journal hears: claims, finished sections and typed events.
  ///
  /// `call` is the newest fresh call reading, nil when there is none; a hold names its mic apps from it.
  internal mutating func record(
    _ event: TimelineEvent,
    call: CallReading?,
    wall: (MonotonicInstant) -> Date
  ) {
    switch event {
    case .planStarted(let task, _):
      planStarted(task: task)

    case .sectionStarted(let label, let length, let autoStarted, let at):
      sectionStarted(label: label, length: length, autoStarted: autoStarted, at: wall(at))

    case .extended, .sectionExtended:
      recordExtension(event, wall: wall)

    case .sectionEnded(_, let outcome, let at):
      sectionEnded(outcome: outcome, at: wall(at))

    case .autoStartReplaced(_, let at):
      openSectionReplaced(at: wall(at))

    case .callHoldStarted, .callHoldEnded:
      recordHold(event, call: call, wall: wall)

    case .breakStarted, .breakExtended, .breakEnded:
      recordBreak(event, wall: wall)

    case .intentionSet(let intention, let at):
      log("intention", detail: intention, at: wall(at))

    case .relabeled(let from, let to, let at):
      relabelOpenSection(to)
      log("relabeled", detail: "\(from) → \(to)", at: wall(at))

    case .reviewed(let label, let review, let at):
      log("review", detail: "\(review.rawValue): \(label)", at: wall(at))
    }
  }

  /// A new plan gets its own id; its sections share it.
  private mutating func planStarted(task: String) {
    plan = CurrentPlan(id: UUID(), task: task)
  }

  private mutating func sectionStarted(label: String, length: SectionLength, autoStarted: Bool, at: Date) {
    let current = plan ?? CurrentPlan(id: UUID(), task: label)
    plan = current
    let section = OpenSection(
      clientID: UUID(),
      planID: current.id,
      task: current.task,
      label: label,
      minutes: length.minutes,
      breakMinutes: length.breakMinutes,
      startedAt: at
    )
    open = section
    let takeoverWindow = Double(Rules.autoStartTakeoverMinutes * TimeUnits.secondsPerMinute)
    let sendAfter = autoStarted ? at.addingTimeInterval(takeoverWindow) : nil
    queue(claim(section, endedAt: nil, sendAfter: sendAfter))
  }

  /// An Extension spends one of the day's allowance and goes up as an `extended` event.
  private mutating func recordExtension(_ event: TimelineEvent, wall: (MonotonicInstant) -> Date) {
    switch event {
    case .extended(let label, let at):
      extensions.spend(at: wall(at))
      log("extended", detail: "\(label) +\(Rules.extensionMinutes) min", at: wall(at))

    case .sectionExtended(_, let length, _):
      openSectionExtended(length)

    default:
      break
    }
  }

  /// The section goes up as finished, and the shared timeline hears when it ended.
  private mutating func sectionEnded(outcome: SectionOutcome, at: Date) {
    guard let section = open else {
      return
    }
    open = nil
    let finished = FinishedSection(
      clientID: section.clientID,
      planID: section.planID,
      task: section.task,
      label: section.label,
      plannedMinutes: section.minutes,
      startedAt: section.startedAt,
      endedAt: max(at, section.startedAt),
      outcome: outcome
    )
    sections = Self.capped(sections + [finished])
    history = (history + [finished]).filter { at.timeIntervalSince($0.startedAt) <= Self.historyLength }
    queue(claim(section, endedAt: finished.endedAt, sendAfter: nil))
    if outcome == .rested { log("rested", detail: section.label, at: at) }
  }

  /// The section goes up under the label it ends with.
  private mutating func relabelOpenSection(_ label: String) {
    guard let section = open else {
      return
    }
    open?.label = label
    for index in claims.indices where claims[index].clientID == section.clientID {
      claims[index].label = label
    }
  }

  /// A plan took over an auto-started section: that section never happened, and its claim never went out.
  private mutating func openSectionReplaced(at: Date) {
    guard let section = open else {
      return
    }
    open = nil
    claims.removeAll { $0.clientID == section.clientID }
    log("auto-start-replaced", detail: section.label, at: at)
  }

  private mutating func recordHold(_ event: TimelineEvent, call: CallReading?, wall: (MonotonicInstant) -> Date) {
    switch event {
    case .callHoldStarted(let label, let reason, let at):
      log("\(reason.rawValue)-hold", detail: Self.holdDetail(label, reason: reason, call: call), at: wall(at))

    case .callHoldEnded(let reason, let capReached, let at):
      let ended = capReached ? "cap reached" : "\(reason.rawValue) ended"
      log("\(reason.rawValue)-hold-ended", detail: ended, at: wall(at))

    default:
      break
    }
  }

  private mutating func recordBreak(_ event: TimelineEvent, wall: (MonotonicInstant) -> Date) {
    switch event {
    case .breakStarted(let length, let at):
      let minutes = Display.wholeMinutes(length)
      // A claim only predicts its break; the section that just ended goes up with the one it got.
      if let ended = history.last, let index = claims.firstIndex(where: { $0.clientID == ended.clientID }) {
        claims[index].breakMinutes = minutes
      }
      log("break", detail: "\(minutes) min", at: wall(at))

    case .breakExtended(let minutes, let at):
      log("break-extended", detail: "+\(minutes) min", at: wall(at))

    default:
      // The next section's start marks the break's end.
      break
    }
  }

  /// The open section runs longer, so the shared timeline hears its new length.
  private mutating func openSectionExtended(_ length: SectionLength) {
    guard var section = open else {
      return
    }
    section.minutes = length.minutes
    section.breakMinutes = length.breakMinutes
    open = section
    queue(claim(section, endedAt: nil, sendAfter: nil))
  }

  private func claim(_ section: OpenSection, endedAt: Date?, sendAfter: Date?) -> NowClaim {
    NowClaim(
      clientID: section.clientID,
      label: section.label,
      plannedMinutes: section.minutes,
      breakMinutes: section.breakMinutes,
      startedAt: section.startedAt,
      endedAt: endedAt,
      sendAfter: sendAfter
    )
  }

  /// A newer claim for the same section replaces one still waiting: the server only needs the latest.
  private mutating func queue(_ claim: NowClaim) {
    if let index = claims.firstIndex(where: { $0.clientID == claim.clientID }) {
      claims[index] = claim
    } else {
      claims = Self.capped(claims + [claim])
    }
  }
}
