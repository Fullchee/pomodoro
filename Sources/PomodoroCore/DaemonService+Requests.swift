import Foundation
import Synchronization

extension DaemonService {
  /// The one way a request changes the timeline: its events are recorded, or the refusal comes back and nothing is.
  private func change(
    at moment: Moment, in state: inout State, _ apply: (inout Timeline) throws(TimelineError) -> [TimelineEvent]
  ) -> DaemonError? {
    let events: [TimelineEvent]
    do {
      events = try apply(&state.timeline)
    } catch {
      return DaemonError(error)
    }
    record(events, at: moment, in: &state)
    return nil
  }

  /// Changes the timeline and answers with the refusal or the status.
  internal func answerChange(
    at moment: Moment, in state: inout State, _ apply: (inout Timeline) throws(TimelineError) -> [TimelineEvent]
  ) -> DaemonResponse {
    let refusal = change(at: moment, in: &state, apply)
    return refusalOrStatus(refusal, state, at: moment)
  }

  internal func refusalOrStatus(_ refusal: DaemonError?, _ state: State, at moment: Moment) -> DaemonResponse {
    refusal.map(DaemonResponse.failure) ?? .status(status(state, at: moment))
  }

  @discardableResult
  internal func begin(_ plan: Plan, autoStarted: Bool, at moment: Moment, in state: inout State) -> DaemonError? {
    let rules = state.config.rules
    let maxMinutes = rules.maxSectionMinutes(zone: zone(state, at: moment))
    return change(at: moment, in: &state) { timeline throws(TimelineError) in
      try timeline.start(plan, at: moment.now, rules: rules, autoStarted: autoStarted, maxMinutes: maxMinutes)
    }
  }

  internal func extend(at moment: Moment, in state: inout State) -> DaemonError? {
    if let refusal = extensionRefusal(state, at: moment) {
      return refusal
    }
    return change(at: moment, in: &state) { timeline throws(TimelineError) in
      try timeline.extend(at: moment.now)
    }
  }

  /// Why an Extension can't run now, or nil when it can.
  private func extensionRefusal(_ state: State, at moment: Moment) -> DaemonError? {
    state.journal.extensions.refusal(
      at: moment.wall,
      rules: state.config.rules,
      timelineIdle: state.timeline.state == .idle
    )
  }

  /// Answers the lock screen's picker. `doing` is the label of the section the break follows.
  internal func checkIn(score: Int, at moment: Moment, in state: inout State) -> DaemonResponse {
    guard CheckInZone(score: score) != nil else {
      return .failure(.invalidScore(score))
    }
    guard checkInDue(state, at: moment), case .onBreak(let rest) = state.timeline.state else {
      return .failure(.checkInNotDue)
    }
    state.journal.checkIn(score: score, doing: rest.section.label, at: moment.wall)
    return .status(status(state, at: moment))
  }

  /// The break lock's prompts, its Day timeline and Stand-up note, the intention the menu bar sets, and the Stop note.
  internal func answerLock(_ request: DaemonRequest, at moment: Moment, in state: inout State) -> DaemonResponse {
    switch request {
    case .checkIn(let score):
      checkIn(score: score, at: moment, in: &state)

    case .skipCheckIn:
      skipCheckIn(at: moment, in: &state)

    case .setIntention(let text):
      answerChange(at: moment, in: &state) { timeline throws(TimelineError) in
        try timeline.setIntention(text, at: moment.now)
      }

    case .review(let answer):
      answerChange(at: moment, in: &state) { timeline throws(TimelineError) in
        try timeline.review(answer, at: moment.now)
      }

    case .extendBreak:
      answerChange(at: moment, in: &state) { timeline throws(TimelineError) in
        try timeline.extendBreak(at: moment.now)
      }

    case .today:
      .today(today(state, at: moment))

    case .standupNote, .setStopNote:
      answerNote(request, at: moment, in: &state)

    case .saveSection(let section):
      saveSection(section, at: moment, in: &state)

    case .deleteSection(let clientID):
      deleteSection(clientID: clientID, at: moment, in: &state)

    default:
      preconditionFailure("answer(_:at:in:) sends only the lock's requests here")
    }
  }

  private func answerNote(_ request: DaemonRequest, at moment: Moment, in state: inout State) -> DaemonResponse {
    switch request {
    case .standupNote(let text):
      standupNote(text, at: moment, in: &state)

    case .setStopNote(let text):
      setStopNote(text, at: moment, in: &state)

    default:
      preconditionFailure("answerLock(_:at:in:) sends only the notes here")
    }
  }

  /// A blank note keeps the last one, so a skipped field never wipes a note sent with Return.
  private func setStopNote(_ text: String, at moment: Moment, in state: inout State) -> DaemonResponse {
    guard let label = status(state, at: moment).section?.label else {
      return .failure(.notWorking)
    }
    let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !note.isEmpty else {
      return .ok
    }
    state.pendingStopNote = note
    state.journal.stopNote(note, label: label, at: moment.wall)
    return .ok
  }

  internal func skipCheckIn(at moment: Moment, in state: inout State) -> DaemonResponse {
    guard checkInDue(state, at: moment) else {
      return .failure(.checkInNotDue)
    }
    state.journal.skipCheckIn(at: moment.wall)
    return .status(status(state, at: moment))
  }

  internal func context(_ state: State, at moment: Moment) -> PlanContext {
    PlanContext(
      now: moment.wall,
      busy: state.lastActivity.busy,
      zone: zone(state, at: moment),
      rules: state.config.rules,
      meetingPatterns: state.config.meetingPatterns,
      status: status(state, at: moment),
      history: state.journal.history
    )
  }

  /// The Journal's sections for today with this Mac's, so the timeline works offline and before an upload.
  internal func today(_ state: State, at moment: Moment) -> [DaySection] {
    state.journalPass.sections(state.journal, day: moment.day)
  }

  /// Only today's sections are drawn, and only time already past can hold work.
  internal func saveSection(_ raw: DaySection, at moment: Moment, in state: inout State) -> DaemonResponse {
    do {
      try state.journalPass.save(raw, now: moment.wall, queue: &state.saved.journal)
    } catch {
      return .failure(error)
    }
    return .today(today(state, at: moment))
  }

  internal func deleteSection(clientID: String, at moment: Moment, in state: inout State) -> DaemonResponse {
    state.journalPass.delete(clientID: clientID, queue: &state.saved.journal)
    return .today(today(state, at: moment))
  }

  internal func standupNote(_ text: String, at moment: Moment, in state: inout State) -> DaemonResponse {
    state.journal.standupNote(text, at: moment.wall)
    return .ok
  }

  /// On the break lock, with the Journal set up, at most once per interval.
  internal func checkInDue(_ state: State, at moment: Moment) -> Bool {
    guard state.config.journal != nil, case .onBreak = state.timeline.state else {
      return false
    }
    return state.journal.checkInDue(at: moment.wall, intervalHours: state.config.rules.checkInIntervalHours)
  }

  internal func status(_ state: State, at moment: Moment) -> Status {
    var status = Status(state.timeline, at: moment.now)
    status.checkInDue = checkInDue(state, at: moment)
    status.extensionsLeft = state.journal.extensions.left(at: moment.wall)
    status.canExtend = extensionRefusal(state, at: moment) == nil
    if state.timeline.state == .idle {
      status.intentionDue = autoStartMinutes(state, at: moment) != nil && state.timeline.pendingIntention == nil
    }
    status.calendar = state.lastActivity.busy.source(at: moment.wall)
    status.meetingHoldToday = meetingHoldToday(state, at: moment)
    status.stopNote = state.stopNote
    return status
  }
}
