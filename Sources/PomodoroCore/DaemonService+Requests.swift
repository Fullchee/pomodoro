import Foundation
import Synchronization

extension DaemonService {
  internal func start(_ plan: Plan, at moment: Moment, in state: inout State) -> DaemonResponse {
    if let refusal = begin(plan, autoStarted: false, at: moment, in: &state) {
      return .failure(refusal)
    }
    return .status(status(state, at: moment))
  }

  @discardableResult
  internal func begin(_ plan: Plan, autoStarted: Bool, at moment: Moment, in state: inout State) -> DaemonError? {
    let rules = state.config.rules
    do {
      let events = try state.timeline.start(
        plan,
        at: moment.now,
        rules: rules,
        autoStarted: autoStarted,
        maxMinutes: rules.maxSectionMinutes(zone: zone(state, at: moment))
      )
      record(events, at: moment, in: &state)
      return nil
    } catch .invalidPlan(let reason) {
      return .invalidPlan(reason)
    } catch {
      return .notIdle
    }
  }

  internal func finish(at moment: Moment, in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.finishSection(at: moment.now), at: moment, in: &state)
    } catch {
      return .failure(.notWorking)
    }
    return .status(status(state, at: moment))
  }

  internal func extend(at moment: Moment, in state: inout State) -> DaemonResponse {
    let idle = state.timeline.state == .idle
    if let refusal = state.journal.extensions.refusal(at: moment.wall, rules: state.config.rules, timelineIdle: idle) {
      return .failure(refusal)
    }
    guard let events = try? state.timeline.extend(at: moment.now) else {
      preconditionFailure("the allowance refuses an idle timeline, the only one extend throws for")
    }
    guard case .working(let active) = state.timeline.state else {
      preconditionFailure("extend always leaves a running section")
    }
    state.journal.extensions.spend(at: moment.wall)
    state.journal.extended(label: active.section.label, at: moment.wall)
    record(events, at: moment, in: &state)
    return .status(status(state, at: moment))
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

  /// The break lock's prompts, its Day timeline and Stand-up note, and the intention the menu bar sets.
  internal func answerLock(_ request: DaemonRequest, at moment: Moment, in state: inout State) -> DaemonResponse {
    switch request {
    case .checkIn(let score):
      checkIn(score: score, at: moment, in: &state)

    case .skipCheckIn:
      skipCheckIn(at: moment, in: &state)

    case .setIntention(let text):
      setIntention(text, at: moment, in: &state)

    case .review(let answer):
      review(answer, at: moment, in: &state)

    case .extendBreak:
      extendBreak(at: moment, in: &state)

    case .today:
      .today(today(state, at: moment))

    case .standupNote(let text):
      standupNote(text, at: moment, in: &state)

    case .saveSection(let section):
      saveSection(section, at: moment, in: &state)

    case .deleteSection(let clientID):
      deleteSection(clientID: clientID, at: moment, in: &state)

    default:
      preconditionFailure("answer(_:in:) sends only the lock's requests here")
    }
  }

  internal func setIntention(_ text: String, at moment: Moment, in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.setIntention(text, at: moment.now), at: moment, in: &state)
    } catch {
      return .failure(.emptyIntention)
    }
    return .status(status(state, at: moment))
  }

  internal func review(_ review: SectionReview, at moment: Moment, in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.review(review, at: moment.now), at: moment, in: &state)
    } catch {
      return .failure(.reviewNotDue)
    }
    return .status(status(state, at: moment))
  }

  internal func extendBreak(at moment: Moment, in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.extendBreak(at: moment.now), at: moment, in: &state)
    } catch {
      return .failure(.notOnBreak)
    }
    return .status(status(state, at: moment))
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
    status.canExtend =
      state.journal.extensions.refusal(
        at: moment.wall,
        rules: state.config.rules,
        timelineIdle: state.timeline.state == .idle
      ) == nil
    if state.timeline.state == .idle {
      status.intentionDue = autoStartMinutes(state, at: moment) != nil && state.timeline.pendingIntention == nil
    }
    status.calendar = state.lastActivity.busy.source(at: moment.wall)
    status.meetingHoldToday = meetingHoldToday(state, at: moment)
    return status
  }
}
