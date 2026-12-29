/// What `pomo status` prints and the app renders.
public struct Status: Codable, Equatable, Sendable {
  /// What the menu bar and lock show now.
  public var phase: Phase
  /// Time left in the section or break; nil when idle.
  public var remainingSeconds: Int?
  /// The section running, or the one the break follows; nil when idle.
  public var section: SectionStatus?
  /// The current settings.
  public var rules: Rules
  /// `start` and `plan` would be accepted now: idle, or an auto-started section in its takeover window.
  public var canStartPlan: Bool
  /// The break lock shows the Storm to Sun picker.
  public var checkInDue = false
  /// Extensions left today.
  public var extensionsLeft = 0
  /// `extend` would be accepted now: a section or break is on, in the work day, with an extension left.
  public var canExtend = false
  /// The lock asks for the next section's intention: on a break, and while idle when auto-start waits for one.
  ///
  /// Once a break's time is up, the lock holds until it's set.
  public var intentionDue = false
  /// The plan's label for the section after this break, offered as its intention; nil after a plan's last section.
  public var nextLabel: String?
  /// The planned minutes of the section after this break; nil after a plan's last section.
  public var nextMinutes: Int?
  /// The break lock asks "Did you do it?" about the section it follows.
  public var reviewDue = false
  /// Whether auto-start can see today's calendar; the daemon fills it in.
  public var calendar = BusyTimes.Source.ok
  /// Whether a Held meeting can still hold today's break; the daemon fills it in.
  public var meetingHoldToday = MeetingHoldToday.off
  /// The Stop note typed in the run before the running Work session; the daemon fills it in.
  public var stopNote: String?

  /// Reads the status of a timeline at the given instant.
  public init(_ timeline: Timeline, at now: MonotonicInstant) {
    phase = timeline.phase(at: now)
    rules = timeline.rules
    remainingSeconds = timeline.remaining(at: now).map(Display.wholeSeconds)
    canStartPlan = timeline.canStartPlan(at: now)
    switch timeline.state {
    case .idle:
      section = nil

    case .working(let active), .callHold(let active, _):
      section = SectionStatus(
        active.plan,
        index: active.index,
        minutes: active.minutes,
        outcome: nil,
        breakLength: timeline.breakLength(after: active, endingAt: max(active.endsAt, now)),
        autoStarted: active.autoStarted
      )

    case .onBreak(let rest):
      section = SectionStatus(
        rest.plan,
        index: rest.index,
        minutes: rest.minutes,
        outcome: rest.outcome,
        breakLength: rest.endsAt - rest.startedAt,
        autoStarted: false
      )
      section?.workMinutes = rest.workMinutes
      section?.breakLengthenedBy = rest.lengthenedBy
      intentionDue = rest.intention == nil
      reviewDue = rest.reviewDue
      nextLabel = rest.nextSection?.label
      nextMinutes = rest.nextSection?.minutes
    }
  }

  /// Time left once `elapsed` has passed since this status was read.
  ///
  /// The app counts down with it between polls,
  /// so a daemon restart mid-break doesn't lift the lock early.
  public func remaining(after elapsed: Duration) -> Duration? {
    remainingSeconds.map { max(.seconds($0) - elapsed, .zero) }
  }

  /// Past the break's time, the lock holds until the intention is set.
  public func holdsForIntention(remaining: Duration) -> Bool {
    phase == .onBreak && intentionDue && remaining <= .zero
  }
}
