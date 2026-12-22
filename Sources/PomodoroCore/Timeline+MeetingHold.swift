/// The Meeting hold: one per Toronto Day, sharing CallHold and its cap with calls; and what shows at an instant.
extension Timeline {
  /// Whether a Held meeting on `day` can still hold a break.
  public func meetingHoldUnused(on day: String) -> Bool {
    meetingHoldDay != day
  }

  /// A call and a Held meeting share one hold, so the earlier cap wins.
  internal func holdCap(_ active: ActiveSection, reason: HoldReason) -> MonotonicInstant {
    let callCap = rules.callDelayCapMinutes
    switch reason {
    case .call:
      return active.endsAt + .minutes(callCap)

    case .meeting:
      return active.endsAt + .minutes(min(callCap, Rules.meetingHoldCapMinutes))
    }
  }

  /// A Held meeting holds a hold it already joined, or starts or joins one while today's Meeting hold is unused and
  /// before its cap.
  internal func meetingHolds(
    _ active: ActiveSection, reason: HoldReason, day: String?, at now: MonotonicInstant
  ) -> Bool {
    guard let day else {
      return false
    }
    switch reason {
    case .meeting:
      return true

    case .call:
      return meetingHoldUnused(on: day) && now < active.endsAt + .minutes(Rules.meetingHoldCapMinutes)
    }
  }

  /// Time left in the current section or break; in a call hold, time until the cap.
  public func remaining(at now: MonotonicInstant) -> Duration? {
    switch state {
    case .idle:
      nil

    case .working(let active):
      max(active.endsAt - now, .zero)

    case .callHold(let active, let reason):
      max(holdCap(active, reason: reason) - now, .zero)

    case .onBreak(let rest):
      max(rest.endsAt - now, .zero)
    }
  }

  /// true when a plan may replace the running section now.
  public func canStartPlan(at now: MonotonicInstant) -> Bool {
    switch state {
    case .idle:
      true

    case .working(let active):
      active.canBeReplaced(at: now)

    case .callHold, .onBreak:
      false
    }
  }

  /// What the menu bar and lock show at the given instant.
  public func phase(at now: MonotonicInstant) -> Phase {
    switch state {
    case .idle:
      .idle

    case .onBreak:
      .onBreak

    case .callHold(_, .call):
      .callHold

    case .callHold(_, .meeting):
      .meetingHold

    case .working(let active):
      active.endsAt - now <= .minutes(rules.warningMinutes) ? .warning : .working
    }
  }
}
