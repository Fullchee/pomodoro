public import Foundation

/// What the app last heard from the daemon, and the `AppScreen` it gives at any instant.
///
/// Give it every answer; it keeps the last status through a failure, so a Break stays locked until its own end.
public struct DaemonView: Sendable {
  /// Why the last request failed, or nil once a newer status arrives.
  public private(set) var error: DaemonError?
  private var status: Status?
  private var statusReadAt = MonotonicInstant(nanoseconds: 0)
  private var extensionPending = false

  /// A refused request leaves the daemon reachable.
  private var isUnreachable: Bool {
    guard case .unreachable = error else {
      return false
    }
    return true
  }

  /// Nothing heard yet.
  public init() {
    // Every field starts at its default.
  }

  /// Takes in an answer that arrived at `now`; one with no status or failure changes nothing.
  public mutating func apply(_ response: DaemonResponse, at now: MonotonicInstant) {
    switch response {
    case .status(let fresh):
      status = fresh
      statusReadAt = now
      error = nil

    case .failure(let failure):
      error = failure

    case .ok, .settings, .context, .today:
      break
    }
  }

  /// Whether an Extension may be sent now: false while one waits for its answer.
  ///
  /// A poll answered before the Extension still shows the old Break, so a second click would spend another one.
  public mutating func beginExtension() -> Bool {
    guard !extensionPending else {
      return false
    }
    extensionPending = true
    return true
  }

  /// Takes in the answer to the Extension that `beginExtension` allowed.
  public mutating func endExtension(_ response: DaemonResponse, at now: MonotonicInstant) {
    extensionPending = false
    apply(response, at: now)
  }

  /// The plan's next Work session for the Day timeline, or nil off a Break or after a plan's last one.
  public func upcoming(breakEndsAt: Date) -> DayLayout.Upcoming? {
    status.flatMap { DayLayout.Upcoming(after: $0, breakEndsAt: breakEndsAt) }
  }

  /// What the app shows at `now`, counting down from the last status.
  public func screen(at now: MonotonicInstant) -> AppScreen {
    AppScreen(
      status: status,
      elapsed: now - statusReadAt,
      daemonUnreachable: isUnreachable,
      extendPending: extensionPending
    )
  }
}
