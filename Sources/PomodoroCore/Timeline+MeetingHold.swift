/// The Meeting hold: one per Toronto Day, sharing CallHold and its cap with calls.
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
}
