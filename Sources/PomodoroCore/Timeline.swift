import Foundation

/// The state model.
///
/// Only `extend` adds time to a section or ends a break early; the daemon limits when it may run.
public struct Timeline: Codable, Equatable, Sendable {
  /// The settings the timeline runs by.
  public let rules: Rules
  /// What the timeline is doing now.
  public private(set) var state: TimelineState = .idle
  /// Tamper penalty waiting for the next break, capped by the rules.
  public private(set) var penalty: Duration
  /// An intention set after a plan's last section, waiting to label the next manual or auto-started section.
  public private(set) var pendingIntention: String?

  /// The waiting tamper penalty in whole minutes.
  public var penaltyMinutes: Int { Int(penalty.components.seconds) / TimeUnits.secondsPerMinute }

  /// Creates an idle timeline with the given settings, penalty and waiting intention.
  public init(rules: Rules = Rules(), penalty: Duration = .zero, pendingIntention: String? = nil) {
    self.rules = rules
    self.penalty = penalty
    self.pendingIntention = pendingIntention
  }

  /// Decodes a timeline, including one saved before tamper penalties existed.
  ///
  /// A timeline saved before tamper penalties still loads, so an upgrade mid-break keeps the break.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    rules = try container.decode(Rules.self, forKey: .rules)
    state = try container.decode(TimelineState.self, forKey: .state)
    penalty = try container.decodeIfPresent(Duration.self, forKey: .penalty) ?? .zero
    pendingIntention = try container.decodeIfPresent(String.self, forKey: .pendingIntention)
  }

  /// Starts a plan when idle, or in place of an auto-started section still in its takeover window.
  ///
  /// A takeover counts from the auto-start, so it never gives a section more time than starting then would.
  public mutating func start(
    _ plan: Plan, at now: MonotonicInstant, autoStarted: Bool = false
  ) throws(TimelineError) -> [TimelineEvent] {
    var events: [TimelineEvent] = []
    var startAt = now
    switch state {
    case .idle:
      break

    case .working(let active) where canTakeOver(active, at: now):
      startAt = active.startedAt
      events.append(.autoStartReplaced(label: active.section.label, at: now))

    default:
      throw .notIdle
    }
    do {
      try plan.validate()
    } catch {
      throw .invalidPlan(error)
    }
    let labelled = labelledByPendingIntention(plan)
    pendingIntention = nil
    return events + [startSection(labelled, index: 0, autoStarted: autoStarted, at: startAt)]
  }

  /// An agent's plan names its own sections; only an untitled manual or auto-started section takes the intention.
  private func labelledByPendingIntention(_ plan: Plan) -> Plan {
    guard let pendingIntention, plan.sections.count == 1, plan.sections[0].label == Plan.untitled else {
      return plan
    }
    return .single(minutes: plan.sections[0].minutes, label: pendingIntention)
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

    case .working(let active):
      let (renamed, events) = relabel(active, to: intention, at: now)
      state = .working(renamed)
      return events

    case .callHold(let active):
      let (renamed, events) = relabel(active, to: intention, at: now)
      state = .callHold(renamed)
      return events

    case .onBreak(var rest):
      rest.intention = intention
      state = .onBreak(rest)
      let set = TimelineEvent.intentionSet(intention, at: now)
      return rest.canEnd(at: now) ? [set] + endBreak(rest, endedAt: now, nextSectionAt: now) : [set]
    }
  }

  private func relabel(
    _ active: ActiveSection, to label: String, at now: MonotonicInstant
  ) -> (ActiveSection, [TimelineEvent]) {
    guard label != active.section.label else {
      return (active, [])
    }
    var renamed = active
    renamed.plan.sections[active.index].label = label
    return (renamed, [.relabeled(from: active.section.label, to: label, at: now)])
  }

  /// The break lock's "Did you do it?", answered once per break.
  public mutating func review(
    _ review: SectionReview, at now: MonotonicInstant
  ) throws(TimelineError) -> [TimelineEvent] {
    guard case .onBreak(var rest) = state, rest.review == nil else {
      throw .reviewNotDue
    }
    rest.review = review
    state = .onBreak(rest)
    return [.reviewed(label: rest.section.label, review: review, at: now)]
  }

  /// true when a plan may replace the running section now.
  public func canStartPlan(at now: MonotonicInstant) -> Bool {
    switch state {
    case .idle:
      true

    case .working(let active):
      canTakeOver(active, at: now)

    case .callHold, .onBreak:
      false
    }
  }

  private func canTakeOver(_ active: ActiveSection, at now: MonotonicInstant) -> Bool {
    active.autoStarted && now - active.startedAt < .minutes(Rules.autoStartTakeoverMinutes)
  }

  /// `pomo done`: ends the section and starts its break now.
  ///
  /// In a call hold the section already ran out.
  public mutating func finishSection(at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    switch state {
    case .working(let active):
      return startBreak(after: active, outcome: .done, at: now)

    case .callHold(let active):
      return [.callHoldEnded(capReached: false, at: now)] + startBreak(after: active, outcome: .missed, at: now)

    case .idle, .onBreak:
      throw .notWorking
    }
  }

  /// Adds `Rules.extensionMinutes` to the section, or ends the break with a run of that length.
  ///
  /// In a call hold the section already ran out, so the extension counts from now.
  /// An ended break's tamper penalty moves to the next break, so an extension never skips a penalty.
  public mutating func extend(at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    let added = Rules.extensionMinutes
    switch state {
    case .idle:
      throw .notWorking

    case .working(var active):
      // Extending commits to the section, so a plan can no longer take it over.
      active.autoStarted = false
      active.minutes += added
      active.endsAt += .minutes(added)
      state = .working(active)
      return [.sectionExtended(label: active.section.label, minutes: active.minutes, at: now)]

    case .callHold(var active):
      // The run's length includes the time held, so the Journal's end matches `endsAt`.
      active.minutes = Display.wholeMinutes(now - active.startedAt) + added
      active.endsAt = now + .minutes(added)
      state = .working(active)
      return [
        .callHoldEnded(capReached: false, at: now),
        .sectionExtended(label: active.section.label, minutes: active.minutes, at: now),
      ]

    case .onBreak(let rest):
      penalty = min(penalty + rest.penalty, .minutes(rules.tamperPenaltyCapMinutes))
      let run = ActiveSection(plan: rest.plan, index: rest.index, minutes: added, startedAt: now, autoStarted: false)
      state = .working(run)
      return [.breakEnded(at: now), .sectionStarted(label: run.section.label, minutes: added, at: now)]
    }
  }

  /// Applies every deadline up to `now`, so one call catches up after a long sleep.
  /// `inCall` is the call state now; a section that ran out waits in CallHold while it's true, up to the cap.
  public mutating func advance(to now: MonotonicInstant, inCall: Bool = false) -> [TimelineEvent] {
    var events: [TimelineEvent] = []
    while true {
      switch state {
      case .working(let active) where active.endsAt <= now:
        if inCall {
          state = .callHold(active)
          events.append(.callHoldStarted(label: active.section.label, at: active.endsAt))
        } else {
          events += startBreak(after: active, outcome: .missed, at: active.endsAt)
        }

      case .callHold(let active):
        let capAt = holdCap(active)
        if capAt <= now {
          events.append(.callHoldEnded(capReached: true, at: capAt))
          events += startBreak(after: active, outcome: .missed, at: capAt)
        } else if !inCall {
          events.append(.callHoldEnded(capReached: false, at: now))
          events += startBreak(after: active, outcome: .missed, at: now)
        } else {
          return events
        }

      case .onBreak(let rest) where rest.canEnd(at: now):
        events += endBreak(rest, endedAt: rest.endsAt, nextSectionAt: rest.endsAt)

      default:
        return events
      }
    }
  }

  /// A sleep at least as long as the section's break ends the section and counts as its break.
  ///
  /// Sleep ends any call, so a call hold turns into the break when the Mac sleeps.
  /// A break that ends in sleep starts the next section on wake, so no work time passes with the lid shut.
  public mutating func systemSlept(from asleep: MonotonicInstant, to awake: MonotonicInstant) -> [TimelineEvent] {
    var events = advance(to: asleep)
    switch state {
    case .working(let active) where awake - asleep >= breakLength(afterSectionMinutes: active.minutes):
      events += rest(active, at: asleep)

    case .onBreak(let rest) where rest.canEnd(at: awake):
      events += endBreak(rest, endedAt: rest.endsAt, nextSectionAt: awake)

    default:
      break
    }
    return events + advance(to: awake)
  }

  /// Idle at least as long as the section's break ends the section and counts as its break.
  ///
  /// Only idle inside the section counts, so idle through the previous break doesn't end the next section.
  public mutating func idle(since idleStart: MonotonicInstant, at now: MonotonicInstant) -> [TimelineEvent] {
    guard case .working(let active) = state else {
      return []
    }
    let from = max(idleStart, active.startedAt)
    guard now - from >= breakLength(afterSectionMinutes: active.minutes) else {
      return []
    }
    return rest(active, at: from)
  }

  /// One tamper event: the next break gets longer, up to the cap.
  public mutating func addTamperPenalty() {
    penalty = min(penalty + .minutes(rules.tamperPenaltyMinutes), .minutes(rules.tamperPenaltyCapMinutes))
  }

  /// The break after a section of this length, with any tamper penalty.
  public func breakLength(afterSectionMinutes minutes: Int) -> Duration {
    rules.breakLength(afterSectionMinutes: minutes) + penalty
  }

  /// Time left in the current section or break; in a call hold, time until the cap.
  public func remaining(at now: MonotonicInstant) -> Duration? {
    switch state {
    case .idle:
      nil

    case .working(let active):
      max(active.endsAt - now, .zero)

    case .callHold(let active):
      max(holdCap(active) - now, .zero)

    case .onBreak(let rest):
      max(rest.endsAt - now, .zero)
    }
  }

  /// What the menu bar and lock show at the given instant.
  public func phase(at now: MonotonicInstant) -> Phase {
    switch state {
    case .idle:
      .idle

    case .onBreak:
      .onBreak

    case .callHold:
      .callHold

    case .working(let active):
      active.endsAt - now <= .minutes(rules.warningMinutes) ? .warning : .working
    }
  }

  private func holdCap(_ active: ActiveSection) -> MonotonicInstant {
    active.endsAt + .minutes(rules.callDelayCapMinutes)
  }

  private mutating func startSection(
    _ plan: Plan, index: Int, autoStarted: Bool, at now: MonotonicInstant
  ) -> TimelineEvent {
    let section = plan.sections[index]
    state = .working(
      ActiveSection(plan: plan, index: index, minutes: section.minutes, startedAt: now, autoStarted: autoStarted)
    )
    return .sectionStarted(label: section.label, minutes: section.minutes, at: now)
  }

  /// Resting serves the break, penalty included.
  private mutating func rest(_ active: ActiveSection, at now: MonotonicInstant) -> [TimelineEvent] {
    state = .idle
    penalty = .zero
    return [.sectionEnded(label: active.section.label, outcome: .rested, at: now)]
  }

  private mutating func startBreak(
    after active: ActiveSection, outcome: SectionOutcome, at now: MonotonicInstant
  ) -> [TimelineEvent] {
    let length = breakLength(afterSectionMinutes: active.minutes)
    state = .onBreak(
      ActiveBreak(
        plan: active.plan,
        index: active.index,
        minutes: active.minutes,
        outcome: outcome,
        startedAt: now,
        endsAt: now + length,
        penalty: penalty
      )
    )
    penalty = .zero
    return [
      .sectionEnded(label: active.section.label, outcome: outcome, at: now),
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
