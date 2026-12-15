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
        pendingIntention: state.timeline.pendingIntention,
        meetingHoldDay: state.timeline.meetingHoldDay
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

  /// Limits extensions so extending stays the exception.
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

  /// The break lock's prompts, its Day timeline and Stand-up note, and the intention the menu bar sets.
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

    case .extendBreak:
      extendBreak(in: &state)

    case .today:
      .today(today(state))

    case .standupNote(let text):
      standupNote(text, in: &state)

    case .saveSection(let section):
      saveSection(section, in: &state)

    case .deleteSection(let clientID):
      deleteSection(clientID: clientID, in: &state)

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

  internal func extendBreak(in state: inout State) -> DaemonResponse {
    do {
      record(try state.timeline.extendBreak(at: clock.now), autoStarted: false, in: &state)
    } catch {
      return .failure(.notOnBreak)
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
      meetingPatterns: state.config.meetingPatterns,
      status: status(state),
      history: state.journal.history
    )
  }

  /// The Journal's sections for today with this Mac's, so the timeline works offline and before an upload.
  internal func today(_ state: State) -> [DaySection] {
    let journal = state.journalToday?.sections ?? []
    let local = state.journal.history + state.journal.sections
    let day = JournalDay.of(host.wallClock)
    // Edits still waiting override the Journal's answer, which may predate them.
    return SectionEdit.apply(state.journal.edits, to: DaySection.merge(journal: journal, local: local, day: day))
      .filter { JournalDay.of($0.startedAt) == day }
  }

  /// Only today's sections are drawn, and only time already past can hold work.
  internal func saveSection(_ raw: DaySection, in state: inout State) -> DaemonResponse {
    var section = raw
    section.label = raw.label.trimmingCharacters(in: .whitespacesAndNewlines)
    section.task = raw.task.trimmingCharacters(in: .whitespacesAndNewlines)
    let now = host.wallClock
    if section.label.isEmpty {
      return .failure(.invalidSection("it needs a label."))
    }
    if section.endedAt <= section.startedAt {
      return .failure(.invalidSection("it must end after it starts."))
    }
    if JournalDay.of(section.startedAt) != JournalDay.of(now) || section.endedAt > now {
      return .failure(.invalidSection("it must start today and end by now."))
    }
    state.journal.save(section)
    if let cached = state.journalToday?.sections {
      state.journalToday?.sections = SectionEdit.apply([.saved(section, planID: nil)], to: cached)
    }
    saveJournal(state)
    return .today(today(state))
  }

  internal func deleteSection(clientID: String, in state: inout State) -> DaemonResponse {
    state.journal.delete(clientID: clientID)
    state.journalToday?.sections.removeAll { $0.clientID == clientID }
    saveJournal(state)
    return .today(today(state))
  }

  internal func standupNote(_ text: String, in state: inout State) -> DaemonResponse {
    state.journal.standupNote(text, at: host.wallClock)
    saveJournal(state)
    return .ok
  }

  /// On the break lock, with the Journal set up, at most once per interval.
  internal func checkInDue(_ state: State) -> Bool {
    guard state.config.journal != nil, case .onBreak = state.timeline.state else {
      return false
    }
    return state.journal.checkInDue(at: host.wallClock, intervalHours: state.config.rules.checkInIntervalHours)
  }

  internal func status(_ state: State) -> Status {
    var status = Status(state.timeline, at: clock.now)
    status.checkInDue = checkInDue(state)
    status.extensionsLeft = extensionsLeft(state)
    status.canExtend = extensionRefusal(state) == nil
    if state.timeline.state == .idle {
      status.intentionDue = autoStartMinutes(state) != nil && state.timeline.pendingIntention == nil
    }
    status.calendar = busy(state).source
    status.meetingHoldToday = meetingHoldToday(state)
    return status
  }
}
