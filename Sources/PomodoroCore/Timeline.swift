/// How a section ended.
public enum SectionOutcome: String, Codable, Equatable, Sendable {
  /// Finished early or on time with `done`.
  case done
  /// The lock came down first.
  case missed
  /// Sleep (or, from M3, idle) at least as long as the break ended it; that time counts as the break.
  case rested
}

public struct ActiveSection: Codable, Equatable, Sendable {
  public var plan: Plan
  public var index: Int
  public var startedAt: MonotonicInstant
  public var endsAt: MonotonicInstant

  public var section: PlannedSection { plan.sections[index] }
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
  case onBreak(ActiveBreak)
}

/// What the menu bar and lock show. Warning is working with the warning lead or less left.
public enum Phase: String, Codable, Equatable, Sendable {
  case idle
  case working
  case warning
  case onBreak = "break"
}

public enum TimelineEvent: Equatable, Sendable {
  case sectionStarted(label: String, minutes: Int, at: MonotonicInstant)
  case sectionEnded(label: String, outcome: SectionOutcome, at: MonotonicInstant)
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

  public init(rules: Rules = Rules()) {
    self.rules = rules
  }

  public mutating func start(_ plan: Plan, at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    guard state == .idle else { throw .notIdle }
    do {
      try plan.validate()
    } catch {
      throw .invalidPlan(error)
    }
    return [startSection(plan, index: 0, at: now)]
  }

  /// `pomo done`: ends the section as done and starts its break now.
  public mutating func finishSection(at now: MonotonicInstant) throws(TimelineError) -> [TimelineEvent] {
    guard case .working(let active) = state else { throw .notWorking }
    return startBreak(after: active, outcome: .done, at: now)
  }

  /// Applies every deadline up to `now`, so one call catches up after a long sleep.
  public mutating func advance(to now: MonotonicInstant) -> [TimelineEvent] {
    var events: [TimelineEvent] = []
    while true {
      switch state {
      case .working(let active) where active.endsAt <= now:
        events += startBreak(after: active, outcome: .missed, at: active.endsAt)
      case .onBreak(let rest) where rest.endsAt <= now:
        events += endBreak(rest)
      default:
        return events
      }
    }
  }

  /// A sleep at least as long as the section's break ends the section and counts as its break.
  public mutating func systemSlept(from asleep: MonotonicInstant, to awake: MonotonicInstant) -> [TimelineEvent] {
    var events = advance(to: asleep)
    if case .working(let active) = state,
      awake - asleep >= rules.breakLength(afterSectionMinutes: active.section.minutes)
    {
      state = .idle
      events.append(.sectionEnded(label: active.section.label, outcome: .rested, at: asleep))
    }
    return events + advance(to: awake)
  }

  /// Time left in the current section or break.
  public func remaining(at now: MonotonicInstant) -> Duration? {
    switch state {
    case .idle: nil
    case .working(let active): max(active.endsAt - now, .zero)
    case .onBreak(let rest): max(rest.endsAt - now, .zero)
    }
  }

  public func phase(at now: MonotonicInstant) -> Phase {
    switch state {
    case .idle: .idle
    case .onBreak: .onBreak
    case .working(let active):
      active.endsAt - now <= .seconds(60 * rules.warningMinutes) ? .warning : .working
    }
  }

  private mutating func startSection(_ plan: Plan, index: Int, at now: MonotonicInstant) -> TimelineEvent {
    let section = plan.sections[index]
    state = .working(
      ActiveSection(plan: plan, index: index, startedAt: now, endsAt: now + .seconds(60 * section.minutes)))
    return .sectionStarted(label: section.label, minutes: section.minutes, at: now)
  }

  private mutating func startBreak(
    after active: ActiveSection, outcome: SectionOutcome, at now: MonotonicInstant
  ) -> [TimelineEvent] {
    let length = rules.breakLength(afterSectionMinutes: active.section.minutes)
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
