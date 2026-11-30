/// How a section ended.
public enum SectionOutcome: String, Codable, Equatable, Sendable {
  /// Finished early or on time with `done`.
  case done
  /// The lock came down first.
  case missed
  /// Sleep or idle at least as long as the break ended it; that time counts as the break.
  case rested
}

public struct ActiveSection: Codable, Equatable, Sendable {
  public var plan: Plan
  public var index: Int
  public var startedAt: MonotonicInstant
  public var endsAt: MonotonicInstant
  /// Started by the daemon because I was active with nothing running.
  public var autoStarted: Bool

  public var section: PlannedSection { plan.sections[index] }
}

extension ActiveSection {
  /// A timeline saved before auto-start still loads, so an upgrade keeps the running section.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    plan = try container.decode(Plan.self, forKey: .plan)
    index = try container.decode(Int.self, forKey: .index)
    startedAt = try container.decode(MonotonicInstant.self, forKey: .startedAt)
    endsAt = try container.decode(MonotonicInstant.self, forKey: .endsAt)
    autoStarted = try container.decodeIfPresent(Bool.self, forKey: .autoStarted) ?? false
  }
}

public struct ActiveBreak: Codable, Equatable, Sendable {
  public var plan: Plan
  /// The section this break follows.
  public var index: Int
  public var outcome: SectionOutcome
  public var startedAt: MonotonicInstant
  public var endsAt: MonotonicInstant

  public var section: PlannedSection { plan.sections[index] }
}

public enum TimelineState: Codable, Equatable, Sendable {
  case idle
  case working(ActiveSection)
  /// The section ran out during a call; the break waits for the call to end or the cap.
  case callHold(ActiveSection)
  case onBreak(ActiveBreak)
}

/// What the menu bar and lock show. Warning is working with the warning lead or less left.
public enum Phase: String, Codable, Equatable, Sendable {
  case idle
  case working
  case warning
  case callHold
  case onBreak = "break"
}

public enum TimelineEvent: Equatable, Sendable {
  case sectionStarted(label: String, minutes: Int, at: MonotonicInstant)
  case sectionEnded(label: String, outcome: SectionOutcome, at: MonotonicInstant)
  /// A plan took over an auto-started section in its first minutes.
  case autoStartReplaced(label: String, at: MonotonicInstant)
  case callHoldStarted(label: String, at: MonotonicInstant)
  case callHoldEnded(capReached: Bool, at: MonotonicInstant)
  case breakStarted(length: Duration, at: MonotonicInstant)
  case breakEnded(at: MonotonicInstant)
}

public enum TimelineError: Error, Equatable, Sendable {
  case notIdle
  case notWorking
  case invalidPlan(PlanError)
}

/// The state model. No transition adds time to a section or shortens a break.
public struct Timeline: Codable, Equatable, Sendable {
  public let rules: Rules
  public private(set) var state: TimelineState = .idle
  /// Tamper penalty waiting for the next break, capped by the rules.
  public private(set) var penalty: Duration

  public init(rules: Rules = Rules(), penalty: Duration = .zero) {
    self.rules = rules
    self.penalty = penalty
  }

  /// Starts a plan when idle, or in place of an auto-started section still in its takeover window.
  /// A takeover counts from the auto-start, so it never gives a section more time than starting then would.
  public mutating func start(
    _ plan: Plan, autoStarted: Bool = false, at now: MonotonicInstant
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
    return events + [startSection(plan, index: 0, autoStarted: autoStarted, at: startAt)]
  }

  /// true when a plan may replace the running section now.
  public func canStartPlan(at now: MonotonicInstant) -> Bool {
    switch state {
    case .idle: true
    case .working(let active): canTakeOver(active, at: now)
    case .callHold, .onBreak: false
    }
  }

  private func canTakeOver(_ active: ActiveSection, at now: MonotonicInstant) -> Bool {
    active.autoStarted && now - active.startedAt < .seconds(60 * Rules.autoStartTakeoverMinutes)
  }

  /// `pomo done`: ends the section and starts its break now. In a call hold the section already ran out.
  public mutating func finishSection(at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    switch state {
    case .working(let active): return startBreak(after: active, outcome: .done, at: now)
    case .callHold(let active): return [.callHoldEnded(capReached: false, at: now)] + startBreak(after: active, outcome: .missed, at: now)
    case .idle, .onBreak: throw .notWorking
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
      case .onBreak(let rest) where rest.endsAt <= now:
        events += endBreak(rest)
      default:
        return events
      }
    }
  }

  /// A sleep at least as long as the section's break ends the section and counts as its break.
  /// Sleep ends any call, so a call hold turns into the break when the Mac sleeps.
  public mutating func systemSlept(from asleep: MonotonicInstant, to awake: MonotonicInstant) -> [TimelineEvent] {
    var events = advance(to: asleep)
    if case .working(let active) = state, awake - asleep >= breakLength(afterSectionMinutes: active.section.minutes) {
      events += rest(active, at: asleep)
    }
    return events + advance(to: awake)
  }

  /// Idle at least as long as the section's break ends the section and counts as its break.
  /// Only idle inside the section counts, so idle through the previous break doesn't end the next section.
  public mutating func idle(since idleStart: MonotonicInstant, at now: MonotonicInstant) -> [TimelineEvent] {
    guard case .working(let active) = state else { return [] }
    let from = max(idleStart, active.startedAt)
    guard now - from >= breakLength(afterSectionMinutes: active.section.minutes) else { return [] }
    return rest(active, at: from)
  }

  /// One tamper event: the next break gets longer, up to the cap.
  public mutating func addTamperPenalty() {
    penalty = min(penalty + .seconds(60 * rules.tamperPenaltyMinutes), .seconds(60 * rules.tamperPenaltyCapMinutes))
  }

  public var penaltyMinutes: Int { Int(penalty.components.seconds / 60) }

  /// The break after a section of this length, with any tamper penalty.
  public func breakLength(afterSectionMinutes minutes: Int) -> Duration {
    rules.breakLength(afterSectionMinutes: minutes) + penalty
  }

  /// Time left in the current section or break; in a call hold, time until the cap.
  public func remaining(at now: MonotonicInstant) -> Duration? {
    switch state {
    case .idle: nil
    case .working(let active): max(active.endsAt - now, .zero)
    case .callHold(let active): max(holdCap(active) - now, .zero)
    case .onBreak(let rest): max(rest.endsAt - now, .zero)
    }
  }

  public func phase(at now: MonotonicInstant) -> Phase {
    switch state {
    case .idle: .idle
    case .onBreak: .onBreak
    case .callHold: .callHold
    case .working(let active):
      active.endsAt - now <= .seconds(60 * rules.warningMinutes) ? .warning : .working
    }
  }

  private func holdCap(_ active: ActiveSection) -> MonotonicInstant {
    active.endsAt + .seconds(60 * rules.callDelayCapMinutes)
  }

  private mutating func startSection(
    _ plan: Plan, index: Int, autoStarted: Bool = false, at now: MonotonicInstant
  ) -> TimelineEvent {
    let section = plan.sections[index]
    state = .working(
      ActiveSection(
        plan: plan, index: index, startedAt: now, endsAt: now + .seconds(60 * section.minutes),
        autoStarted: autoStarted))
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
    let length = breakLength(afterSectionMinutes: active.section.minutes)
    penalty = .zero
    state = .onBreak(
      ActiveBreak(plan: active.plan, index: active.index, outcome: outcome, startedAt: now, endsAt: now + length))
    return [
      .sectionEnded(label: active.section.label, outcome: outcome, at: now),
      .breakStarted(length: length, at: now),
    ]
  }

  private mutating func endBreak(_ rest: ActiveBreak) -> [TimelineEvent] {
    let next = rest.index + 1
    guard next < rest.plan.sections.count else {
      state = .idle
      return [.breakEnded(at: rest.endsAt)]
    }
    return [.breakEnded(at: rest.endsAt), startSection(rest.plan, index: next, at: rest.endsAt)]
  }
}

extension Timeline {
  /// A timeline saved before tamper penalties still loads, so an upgrade mid-break keeps the break.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    rules = try container.decode(Rules.self, forKey: .rules)
    state = try container.decode(TimelineState.self, forKey: .state)
    penalty = try container.decodeIfPresent(Duration.self, forKey: .penalty) ?? .zero
  }
}
