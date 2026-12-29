/// The Break each run gets: what its work earned, plus the Storm or Rain minutes.
extension Timeline {
  /// The Break after `active` if it ends at `end`.
  internal func breakLength(after active: ActiveSection, endingAt end: MonotonicInstant) -> Duration {
    active.earnedBreak(endingAt: end) + .minutes(rules.extraBreakMinutes(zone: checkInZone))
  }

  /// The run's length now, with its Break if it ends on time.
  internal func length(of active: ActiveSection) -> SectionLength {
    SectionLength(
      minutes: active.minutes,
      breakMinutes: Display.wholeMinutes(breakLength(after: active, endingAt: active.endsAt))
    )
  }

  /// The event for the run's start.
  internal func started(_ run: ActiveSection) -> TimelineEvent {
    .sectionStarted(label: run.section.label, length: length(of: run), autoStarted: run.autoStarted, at: run.startedAt)
  }
}
