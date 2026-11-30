import Foundation
import Synchronization

extension DaemonService {
  internal func start(_ plan: Plan, in state: inout State) -> DaemonResponse {
    if let refusal = begin(plan, autoStarted: false, in: &state) {
      return .failure(refusal)
    }
    return .status(status(state))
  }

  @discardableResult
  internal func begin(_ plan: Plan, autoStarted: Bool, in state: inout State) -> DaemonError? {
    // Settings changed mid-section apply from the next start.
    if state.timeline.state == .idle {
      state.timeline = Timeline(
        rules: state.config.rules,
        penalty: state.timeline.penalty,
        pendingIntention: state.timeline.pendingIntention
      )
    }
    // Only a plan that could start otherwise hears about the cap, so "not idle" and fixed rules come first.
    let cap = state.config.rules.maxSectionMinutes(zone: zone(state))
    if !autoStarted, state.timeline.canStartPlan(at: clock.now), (try? plan.validate()) != nil {
      do {
        try plan.validate(stormOrRainCap: cap)
      } catch {
        return .invalidPlan(error)
      }
    }
    do {
      let events = try state.timeline.start(plan, at: clock.now, autoStarted: autoStarted)
      state.journal.planStarted(task: Status(state.timeline, at: clock.now).section?.task ?? plan.task)
      record(events, autoStarted: autoStarted, in: &state)
      return nil
    } catch .invalidPlan(let reason) {
      return .invalidPlan(reason)
    } catch {
      return .notIdle
    }
  }

  internal func finish(in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.finishSection(at: clock.now), autoStarted: false, in: &state)
    } catch {
      return .failure(.notWorking)
    }
    return .status(status(state))
  }

  internal func extend(in state: inout State) -> DaemonResponse {
    if let refusal = extensionRefusal(state) {
      return .failure(refusal)
    }
    guard let events = try? state.timeline.extend(at: clock.now) else {
      preconditionFailure("extensionRefusal refuses an idle timeline, the only one extend throws for")
    }
    guard case .working(let active) = state.timeline.state else {
      preconditionFailure("extend always leaves a running section")
    }
    state.journal.extended(label: active.section.label, at: host.wallClock)
    record(events, autoStarted: false, in: &state)
    return .status(status(state))
  }

  /// Refused outside the work day and past the daily limit, so extending stays the exception.
  internal func extensionRefusal(_ state: State) -> DaemonError? {
    let rules = state.config.rules
    if state.timeline.state == .idle {
      return .notWorking
    }
    if !rules.isWorkHours(at: host.wallClock) {
      return .outsideWorkHours(startHour: rules.workDayStartHour, endHour: rules.workDayEndHour)
    }
    if extensionsLeft(state) == 0 {
      return .noExtensionsLeft
    }
    return nil
  }

  internal func extensionsLeft(_ state: State) -> Int {
    max(Rules.extensionsPerDay - state.journal.extensions(on: JournalDay.of(host.wallClock)), 0)
  }

  /// Answers the lock screen's picker. `doing` is the label of the section the break follows.
  internal func checkIn(score: Int, in state: inout State) -> DaemonResponse {
    guard CheckInZone(score: score) != nil else {
      return .failure(.invalidScore(score))
    }
    guard checkInDue(state), case .onBreak(let rest) = state.timeline.state else {
      return .failure(.checkInNotDue)
    }
    state.journal.checkIn(score: score, doing: rest.section.label, at: host.wallClock)
    saveJournal(state)
    return .status(status(state))
  }

  /// The break lock's prompts and the intention the menu bar sets.
  internal func answerLock(_ request: DaemonRequest, in state: inout State) -> DaemonResponse {
    switch request {
    case .checkIn(let score):
      checkIn(score: score, in: &state)

    case .skipCheckIn:
      skipCheckIn(in: &state)

    case .setIntention(let text):
      setIntention(text, in: &state)

    case .review(let answer):
      review(answer, in: &state)

    default:
      preconditionFailure("answer(_:in:) sends only the lock's requests here")
    }
  }

  internal func setIntention(_ text: String, in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.setIntention(text, at: clock.now), autoStarted: false, in: &state)
    } catch {
      return .failure(.emptyIntention)
    }
    return .status(status(state))
  }

  internal func review(_ review: SectionReview, in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.review(review, at: clock.now), autoStarted: false, in: &state)
    } catch {
      return .failure(.reviewNotDue)
    }
    return .status(status(state))
  }

  internal func skipCheckIn(in state: inout State) -> DaemonResponse {
    guard checkInDue(state) else {
      return .failure(.checkInNotDue)
    }
    state.journal.skipCheckIn(at: host.wallClock)
    saveJournal(state)
    return .status(status(state))
  }

  internal func context(_ state: State) -> PlanContext {
    PlanContext(
      now: host.wallClock,
      busy: busy(state),
      zone: zone(state),
      rules: state.config.rules,
      status: status(state),
      history: state.journal.history
    )
  }
}
