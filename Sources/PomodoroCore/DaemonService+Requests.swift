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
      state.timeline = Timeline(rules: state.config.rules, penalty: state.timeline.penalty)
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
      state.journal.planStarted(task: plan.task)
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
      busy: calendar(state),
      zone: zone(state),
      rules: state.config.rules,
      status: status(state),
      history: state.journal.history
    )
  }
}
