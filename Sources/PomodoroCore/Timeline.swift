import Foundation

/// The state model.
///
/// Only `extend` adds time to a section or ends a break early; the daemon limits when it may run.
public struct Timeline: Codable, Equatable, Sendable {
  /// The settings the timeline runs by, fixed from one start to the next.
  public private(set) var rules: Rules
  /// What the timeline is doing now.
  public private(set) var state: TimelineState = .idle
  /// An intention set after a plan's last section or while idle; auto-start waits for it and uses it as the label.
  public private(set) var pendingIntention: String?
  /// The zone of today's newest Check-in, which can lengthen each Break that starts; the daemon keeps it current.
  internal var checkInZone: CheckInZone?
  /// The Toronto Day whose one Meeting hold is used, saved so a daemon restart can't give a second one.
  internal private(set) var meetingHoldDay: String?

  /// Creates an idle timeline with the given settings.
  public init(rules: Rules = Rules()) {
    self.rules = rules
  }

  /// The timeline to go on with after a reboot: idle, with the current settings.
  ///
  /// Monotonic instants reset at boot, so only the used Meeting hold, a Toronto Day, outlives it.
  public func afterReboot(rules: Rules) -> Self {
    var timeline = Self(rules: rules)
    timeline.meetingHoldDay = meetingHoldDay
    return timeline
  }

  /// Starts a plan when idle, or in place of an auto-started section still in its takeover window.
  ///
  /// A takeover counts from the auto-start, so it never gives a section more time than starting then would.
  /// `rules` are the current settings: an idle timeline adopts them, and a takeover keeps the running ones.
  /// Refusals come in order: not idle, then the fixed rules, then `maxMinutes`, today's Storm or Rain cap.
  public mutating func start(
    _ plan: Plan, at now: MonotonicInstant, rules: Rules? = nil, autoStarted: Bool = false, maxMinutes: Int? = nil
  ) throws(TimelineError) -> [TimelineEvent] {
    var events: [TimelineEvent] = []
    var startAt = now
    switch state {
    case .idle:
      if let rules { self.rules = rules }

    case .working(let active) where active.canBeReplaced(at: now):
      startAt = active.startedAt
      events.append(.autoStartReplaced(label: active.section.label, at: now))

    default:
      throw .notIdle
    }
    do {
      try plan.validate(maxMinutes: maxMinutes)
    } catch {
      throw .invalidPlan(error)
    }
    pendingIntention = nil
    events.append(.planStarted(task: plan.task, at: startAt))
    return events + [startSection(plan, index: 0, autoStarted: autoStarted, at: startAt)]
  }

  /// Sets what the next section is for, or renames the running one.
  ///
  /// On a break whose time is up, this ends the break now: the break never ends without an intention.
  public mutating func setIntention(_ text: String, at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    let intention = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !intention.isEmpty else {
      throw .emptyIntention
    }
    switch state {
    case .idle:
      pendingIntention = intention
      return [.intentionSet(intention, at: now)]

    case .working(var active):
      let events = active.relabel(to: intention, at: now)
      state = .working(active)
      return events

    case .callHold(var active, let reason):
      let events = active.relabel(to: intention, at: now)
      state = .callHold(active, reason: reason)
      return events

    case .onBreak(var rest):
      rest.intention = intention
      state = .onBreak(rest)
      let set = TimelineEvent.intentionSet(intention, at: now)
      return rest.canEnd(at: now) ? [set] + endBreak(rest, endedAt: now, nextSectionAt: now) : [set]
    }
  }

  /// The break lock's "Did you do it?", answered once per break.
  public mutating func review(
    _ review: SectionReview, at now: MonotonicInstant
  ) throws(TimelineError) -> [TimelineEvent] {
    guard case .onBreak(var rest) = state, rest.reviewDue else {
      throw .reviewNotDue
    }
    rest.review = review
    state = .onBreak(rest)
    return [.reviewed(label: rest.section.label, review: review, at: now)]
  }

  /// The break lock's extend button.
  ///
  /// A time-up break holding for an intention gets the full extension from now.
  public mutating func extendBreak(at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    guard case .onBreak(var rest) = state else {
      throw .notOnBreak
    }
    rest.endsAt = max(rest.endsAt, now) + .minutes(Rules.breakExtensionMinutes)
    state = .onBreak(rest)
    return [.breakExtended(minutes: Rules.breakExtensionMinutes, at: now)]
  }

  /// `pomo done`: ends the section and starts its break now.
  ///
  /// In a call hold the section already ran out.
  public mutating func finishSection(at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    switch state {
    case .working(let active):
      return startBreak(after: active, outcome: .done, at: now)

    case .callHold(let active, let reason):
      return [.callHoldEnded(reason: reason, capReached: false, at: now)]
        + startBreak(after: active, outcome: .missed, at: now)

    case .idle, .onBreak:
      throw .notWorking
    }
  }

  /// Adds `Rules.extensionMinutes` to the section, or ends the break with a run of that length.
  ///
  /// In a call or meeting hold the section already ran out, so the extension counts from now.
  public mutating func extend(at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    let added = Rules.extensionMinutes
    switch state {
    case .idle:
      throw .notWorking

    case .working(var active):
      // Extending commits to the section, so a plan can no longer take it over.
      active.autoStarted = false
      active.extended = true
      active.minutes += added
      active.endsAt += .minutes(added)
      state = .working(active)
      return [
        .extended(label: active.section.label, at: now),
        .sectionExtended(label: active.section.label, length: length(of: active), at: now),
      ]

    case .callHold(var active, let reason):
      // The run's length includes the time held, so the Journal's end matches `endsAt`.
      active.minutes = Display.wholeMinutes(now - active.startedAt) + added
      active.extended = true
      active.endsAt = now + .minutes(added)
      state = .working(active)
      return [
        .extended(label: active.section.label, at: now),
        .callHoldEnded(reason: reason, capReached: false, at: now),
        .sectionExtended(label: active.section.label, length: length(of: active), at: now),
      ]

    case .onBreak(let rest):
      // The intention set on this break still names the next section, so the next break offers it again.
      var plan = rest.plan
      if let intention = rest.intention, rest.nextSection != nil { plan.sections[rest.index + 1].label = intention }
      var run = ActiveSection(plan: plan, index: rest.index, minutes: added, startedAt: now, autoStarted: false)
      run.extended = true
      state = .working(run)
      return [.extended(label: run.section.label, at: now), .breakEnded(at: now), started(run)]
    }
  }

  /// Passes time up to `reading.now`: sleep or deadlines, then the next event's limit, then idle.
  ///
  /// A Work session that already ran out gets its break, however long the idle time. Calls look idle, so idle only
  /// counts with no call. A section the event ends by now gets its break on the next catch-up.
  public mutating func catchUp(_ reading: MacReading) -> [TimelineEvent] {
    let now = reading.now
    var events =
      reading.didSleep
      ? systemSlept(from: now - reading.slept, to: now)
      : advance(to: now, call: reading.call, heldMeetingDay: reading.heldMeetingDay)
    if let nextEventAt = reading.nextEventAt {
      endSection(by: nextEventAt - .minutes(rules.minutesBeforeEvent(zone: checkInZone)), at: now)
    }
    if let idleSince = reading.idleSince, !reading.inCall {
      events += idle(since: idleSince, at: now)
    }
    return events
  }

  /// Applies every deadline up to `now`, so one call catches up after a long sleep.
  ///
  /// `call` is the call on now, and `heldMeetingDay` the Toronto Day when a Held meeting is on now.
  /// A section that ran out waits in CallHold while either holds, up to the cap.
  private mutating func advance(
    to now: MonotonicInstant, call: CallReading? = nil, heldMeetingDay: String? = nil
  ) -> [TimelineEvent] {
    let inCall = call != nil
    var events: [TimelineEvent] = []
    while true {
      switch state {
      case .working(let active) where active.endsAt <= now:
        let meeting = meetingHolds(active, reason: .call, day: heldMeetingDay, at: now)
        if inCall || meeting {
          let reason: HoldReason = meeting ? .meeting : .call
          state = .callHold(active, reason: reason)
          events.append(.callHoldStarted(label: active.section.label, reason: reason, call: call, at: active.endsAt))
        } else {
          events += startBreak(after: active, outcome: .missed, at: active.endsAt)
        }

      case .callHold(let active, let held):
        let meeting = meetingHolds(active, reason: held, day: heldMeetingDay, at: now)
        // Once a meeting joins, the hold stays a Meeting hold, so a call can't stretch it past the meeting cap.
        let reason: HoldReason = meeting ? .meeting : held
        if meeting, !inCall { meetingHoldDay = heldMeetingDay }
        let capAt = holdCap(active, reason: reason)
        if capAt <= now {
          events.append(.callHoldEnded(reason: reason, capReached: true, at: capAt))
          events += startBreak(after: active, outcome: .missed, at: capAt)
        } else if !inCall, !meeting {
          events.append(.callHoldEnded(reason: reason, capReached: false, at: now))
          events += startBreak(after: active, outcome: .missed, at: now)
        } else {
          state = .callHold(active, reason: reason)
          return events
        }

      case .onBreak(let rest) where rest.canEnd(at: now):
        events += endBreak(rest, endedAt: rest.endsAt, nextSectionAt: rest.endsAt)

      default:
        return events
      }
    }
  }

  /// A sleep at least as long as the break the section earned ends the section and counts as its break.
  ///
  /// Sleep ends any call, so a call hold turns into the break when the Mac sleeps.
  /// A break that ends in sleep starts the next section on wake, so no work time passes with the lid shut.
  private mutating func systemSlept(from asleep: MonotonicInstant, to awake: MonotonicInstant) -> [TimelineEvent] {
    var events = advance(to: asleep)
    switch state {
    case .working(let active) where awake - asleep >= breakLength(after: active, endingAt: asleep):
      events += rest(active, at: asleep)

    case .onBreak(let rest) where rest.canEnd(at: awake):
      events += endBreak(rest, endedAt: rest.endsAt, nextSectionAt: awake)

    default:
      break
    }
    return events + advance(to: awake)
  }

  /// Idle at least as long as the break the section earned ends the section and counts as its break.
  ///
  /// Only idle inside the section counts, so idle through the previous break doesn't end the next section.
  private mutating func idle(since idleStart: MonotonicInstant, at now: MonotonicInstant) -> [TimelineEvent] {
    guard case .working(let active) = state else {
      return []
    }
    let from = max(idleStart, active.startedAt)
    guard now - from >= breakLength(after: active, endingAt: from) else {
      return []
    }
    return rest(active, at: from)
  }

  /// Moves the running section's end up to `deadline`, so its break ends before a calendar event.
  ///
  /// The section keeps at least the shortest section length, and never ends in the past: a skipped break is the
  /// impulse the app exists to stop, so a late calendar event can't backdate one.
  private mutating func endSection(by deadline: MonotonicInstant, at now: MonotonicInstant) {
    if case .working(var active) = state {
      active.endSooner(by: deadline, at: now)
      state = .working(active)
    }
  }

  private mutating func startSection(
    _ plan: Plan, index: Int, autoStarted: Bool, at now: MonotonicInstant
  ) -> TimelineEvent {
    let run = ActiveSection(
      plan: plan, index: index, minutes: plan.sections[index].minutes, startedAt: now, autoStarted: autoStarted
    )
    state = .working(run)
    return started(run)
  }

  private mutating func rest(_ active: ActiveSection, at now: MonotonicInstant) -> [TimelineEvent] {
    state = .idle
    return [.sectionEnded(label: active.section.label, outcome: .rested, breakMinutes: nil, at: now)]
  }

  private mutating func startBreak(
    after active: ActiveSection, outcome: SectionOutcome, at now: MonotonicInstant
  ) -> [TimelineEvent] {
    let length = breakLength(after: active, endingAt: now)
    state = .onBreak(ActiveBreak(after: active, outcome: outcome, at: now, length: length, zone: checkInZone))
    return [
      .sectionEnded(
        label: active.section.label, outcome: outcome, breakMinutes: Display.wholeMinutes(length), at: now
      ),
      .breakStarted(length: length, at: now),
    ]
  }

  /// The intention names the next section; after a plan's last section it waits for the next start.
  private mutating func endBreak(
    _ rest: ActiveBreak, endedAt end: MonotonicInstant, nextSectionAt start: MonotonicInstant
  ) -> [TimelineEvent] {
    guard rest.nextSection != nil else {
      state = .idle
      pendingIntention = rest.intention
      return [.breakEnded(at: end)]
    }
    let next = rest.index + 1
    var plan = rest.plan
    if let intention = rest.intention { plan.sections[next].label = intention }
    return [.breakEnded(at: end), startSection(plan, index: next, autoStarted: false, at: start)]
  }
}
