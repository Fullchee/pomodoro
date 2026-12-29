/// What the app last heard from the daemon, and the `AppScreen` it gives at any instant.
///
/// Give it every answer; it keeps the last status through a failure, so a Break stays locked until its own end.
internal struct DaemonView: Sendable {
  /// Why the last request failed, or nil once a newer status arrives.
  internal private(set) var error: DaemonError?
  private var status: Status?
  private var rest = BreakRest()
  private var statusReadAt = MonotonicInstant(nanoseconds: 0)

  /// A refused request leaves the daemon reachable.
  private var isUnreachable: Bool {
    guard case .unreachable = error else {
      return false
    }
    return true
  }

  /// Takes in an answer that arrived at `now`; one with no status or failure changes nothing.
  internal mutating func apply(_ response: DaemonResponse, at now: MonotonicInstant) {
    switch response {
    case .status(let fresh):
      if status?.phase == .onBreak, fresh.phase != .onBreak { rest.breakEnded() }
      status = fresh
      statusReadAt = now
      error = nil

    case .failure(let failure):
      error = failure

    case .ok, .settings, .context, .today:
      break
    }
  }

  /// Takes the Break on screen to its rest phase; without one, it does nothing.
  internal mutating func startRest() {
    if status?.phase == .onBreak { rest.start() }
  }

  /// What the app shows at `now`, counting down from the last status.
  ///
  /// `extensionPending` hides the Extension: a poll answered before it still shows the old Break, so a second click
  /// would spend another one.
  internal func screen(at now: MonotonicInstant, extensionPending: Bool) -> AppScreen {
    AppScreen(
      status: status,
      elapsed: now - statusReadAt,
      daemonUnreachable: isUnreachable,
      extendPending: extensionPending,
      rest: rest
    )
  }
}
