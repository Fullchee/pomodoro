extension Timeline {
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

  internal func holdCap(_ active: ActiveSection) -> MonotonicInstant {
    active.endsAt + .minutes(rules.callDelayCapMinutes)
  }
}
