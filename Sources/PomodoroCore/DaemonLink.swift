public import Foundation

/// The app's side of its talk with the daemon: every request it sends, and what the last answers put on screen.
///
/// Call `poll` every tick, and draw `screen` every tick and on each `onChange`; `screen` counts down in between. Every
/// refusal goes to `onRefusal` to show, or to `onLog` when nobody would see it or want it. Each task returned ends once
/// its answer is in; nil means nothing was sent.
@preconcurrency
@MainActor
public final class DaemonLink {
  /// Called after an answer, or an Extension under way, may have changed `screen` or `error`.
  public var onChange: (() -> Void)?
  /// Called with a refusal to show, after `onChange`, so a lock that just ended can't cover it.
  public var onRefusal: ((DaemonError) -> Void)?
  /// Called with a line about a refusal that isn't shown.
  public var onLog: ((String) -> Void)?
  private let daemon: DaemonClient
  private let clock: any MonotonicClock
  private var view = DaemonView()
  private var isPolling = false
  private var isFinishing = false

  /// What the app shows now.
  public var screen: AppScreen { view.screen(at: clock.now) }

  /// Why the last request failed, or nil once a newer status arrives.
  public var error: DaemonError? { view.error }

  /// A link that has heard nothing yet.
  public init(daemon: DaemonClient, clock: any MonotonicClock) {
    self.daemon = daemon
    self.clock = clock
  }

  /// Asks for the status, unless the last poll still waits for its answer.
  ///
  /// The poll is `attachApp`, so a daemon restart re-learns which connection is the lock app. `activity` carries what
  /// the root daemon can't read outside the login session.
  @discardableResult
  public func poll(_ activity: Activity) -> Task<Void, Never>? {
    guard !isPolling else {
      return nil
    }
    isPolling = true
    return Task {
      let answer = await daemon.send(.attachApp(activity))
      isPolling = false
      take(answer)
    }
  }

  /// Sends what the user asked for in the menu, on the warning or on a lock; an Extension goes through `extend`.
  ///
  /// A refusal is shown unless a lock covers the screens when it arrives or did when `request` was sent.
  /// A `done` is dropped while another waits, since the daemon would refuse it.
  @discardableResult
  public func send(_ request: DaemonRequest) -> Task<Void, Never>? {
    let isDone = request == .done
    guard !(isDone && isFinishing) else {
      return nil
    }
    if isDone { isFinishing = true }
    let answersLock = screen.lock != nil
    return Task {
      let answer = await daemon.send(request)
      if isDone { isFinishing = false }
      take(answer)
      tellRefusal(answer, quietly: answersLock)
    }
  }

  /// Asks for an Extension, unless the last one still waits for its answer.
  ///
  /// Its refusal is shown even when the lock it was asked on has lifted, since the user expects more work time.
  @discardableResult
  public func extend() -> Task<Void, Never>? {
    guard !view.extensionPending else {
      return nil
    }
    view.extensionPending = true
    onChange?()
    return Task {
      let answer = await daemon.send(.extend)
      view.extensionPending = false
      take(answer)
      tellRefusal(answer, quietly: false)
    }
  }

  /// Reports tampering, which happens during a lock, so a failure is only logged.
  @discardableResult
  public func report(_ report: AppReport) -> Task<Void, Never> {
    deliver(.report(report), orLog: "report not delivered")
  }

  /// Sends the Stand-up note, which the daemon queues for the Journal only if it changed; a failure is only logged.
  @discardableResult
  public func sendStandupNote(_ note: String) -> Task<Void, Never> {
    deliver(.standupNote(note), orLog: "stand-up note not sent")
  }

  /// The plan's next Work session, starting when the Break ends, or nil off a Break or after a plan's last one.
  public func upcoming(at now: Date) -> DayLayout.Upcoming? {
    screen.lock?.breakLeft.flatMap { left in
      view.upcoming(breakEndsAt: now.addingTimeInterval(Double(left.components.seconds)))
    }
  }

  private func take(_ answer: DaemonResponse) {
    view.apply(answer, at: clock.now)
    onChange?()
  }

  private func tellRefusal(_ answer: DaemonResponse, quietly: Bool) {
    guard case .failure(let error) = answer else {
      return
    }
    if quietly || screen.lock != nil {
      onLog?("refused on a lock: \(error.description)")
    } else {
      onRefusal?(error)
    }
  }

  private func deliver(_ request: DaemonRequest, orLog problem: String) -> Task<Void, Never> {
    Task {
      if case .failure(let error) = await daemon.send(request) {
        onLog?("\(problem): \(error.description)")
      }
    }
  }

  deinit {
    // Requests under way keep the link until they end.
  }
}
