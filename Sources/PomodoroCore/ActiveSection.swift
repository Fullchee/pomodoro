/// A section of a plan that is running now.
public struct ActiveSection: Codable, Equatable, Sendable {
  /// The plan the section belongs to.
  public var plan: Plan
  /// The section's position in the plan.
  public var index: Int
  /// When the section started.
  public var startedAt: MonotonicInstant
  /// When the section ends.
  public var endsAt: MonotonicInstant
  /// Started by the daemon because I was active with nothing running.
  public var autoStarted: Bool
  /// How long this run of the section lasts: its planned minutes plus any extensions,
  /// or one extension's minutes when an extension ended its break.
  public var minutes: Int
  /// An Extension added to this run, or this run is an Extension that ended its Break.
  public var extended: Bool

  /// The planned section that is running.
  public var section: PlannedSection { plan.sections[index] }

  /// The run's length now, with the break it earns if it ends on time.
  internal var length: SectionLength {
    SectionLength(minutes: minutes, breakMinutes: Display.wholeMinutes(breakLength(endingAt: endsAt)))
  }

  /// The event for this run's start.
  internal var started: TimelineEvent {
    .sectionStarted(label: section.label, length: length, autoStarted: autoStarted, at: startedAt)
  }

  internal init(
    plan: Plan, index: Int, minutes: Int, startedAt: MonotonicInstant, autoStarted: Bool
  ) {
    self.plan = plan
    self.index = index
    self.minutes = minutes
    self.startedAt = startedAt
    endsAt = startedAt + .minutes(minutes)
    self.autoStarted = autoStarted
    extended = false
  }

  /// Decodes a section, including one saved before auto-start, extensions or scaled breaks existed.
  ///
  /// An older timeline still loads, so an upgrade keeps the running section.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    plan = try container.decode(Plan.self, forKey: .plan)
    index = try container.decode(Int.self, forKey: .index)
    startedAt = try container.decode(MonotonicInstant.self, forKey: .startedAt)
    endsAt = try container.decode(MonotonicInstant.self, forKey: .endsAt)
    autoStarted = try container.decodeIfPresent(Bool.self, forKey: .autoStarted) ?? false
    minutes = try container.decodeIfPresent(Int.self, forKey: .minutes) ?? plan.sections[index].minutes
    // Only an Extension moves a run off its planned minutes: one adds to them, one that ends a Break replaces them.
    extended = try container.decodeIfPresent(Bool.self, forKey: .extended) ?? (minutes != plan.sections[index].minutes)
  }

  /// Minutes worked by `end`; a hold counts, so a call that runs on earns a longer break.
  internal func workMinutes(endingAt end: MonotonicInstant) -> Int {
    Display.wholeMinutes(end - startedAt)
  }

  /// The break this run earns if it ends at `end`.
  internal func breakLength(endingAt end: MonotonicInstant) -> Duration {
    .minutes(Rules.breakMinutes(afterWorkMinutes: workMinutes(endingAt: end), extended: extended))
  }

  /// true when a plan may still take over this run.
  internal func canBeReplaced(at now: MonotonicInstant) -> Bool {
    autoStarted && now - startedAt < .minutes(Rules.autoStartTakeoverMinutes)
  }

  /// Renames the running section; the same label changes nothing.
  internal mutating func relabel(to label: String, at now: MonotonicInstant) -> [TimelineEvent] {
    let old = section.label
    guard label != old else {
      return []
    }
    plan.sections[index].label = label
    return [.relabeled(from: old, to: label, at: now)]
  }

  /// Moves the end up to `deadline`, which leaves room for the shortest break, less any longer break earned by then.
  ///
  /// The run keeps at least the shortest section length, and never ends before `now`.
  internal mutating func endSooner(by deadline: MonotonicInstant, at now: MonotonicInstant) {
    let shortest = startedAt + .minutes(Rules.sectionMinutes.lowerBound)
    let longerBreak = breakLength(endingAt: min(endsAt, deadline)) - Rules.breakLength
    endsAt = min(endsAt, max(deadline - longerBreak, shortest, now))
  }
}
