/// The app's side of its talk with the daemon: every request it sends, and what the last answers put on screen.
///
/// Call `poll` every tick, and draw `screen` every tick and on each `onChange`; `screen` counts down in between. Every
/// refusal goes to `onRefusal` to show, or to `onLog` when nobody would see it or want it. Each task returned ends once
/// its answer is in; nil means nothing was sent.
@preconcurrency
@MainActor
public final class DaemonLink {
  /// Where a request's refusal goes.
  private enum Refusal: Equatable {
    /// Never shown, and the answer leaves the screen alone; the log line starts with this problem.
    case onlyLogged(String)
    /// Shown unless a lock covers the screens when it arrives or did when the request was sent.
    case shown
    /// Shown unless a lock covers the screens when it arrives.
    case shownAfterLock
  }

  /// How each request waits for its answer and where its refusal goes.
  private struct Delivery {
    /// Whether a second one is dropped while the first waits for its answer.
    let isOneAtATime: Bool
    let refusal: Refusal

    init(of request: DaemonRequest) {
      switch request {
      case .done:
        // The daemon would refuse the second one.
        (isOneAtATime, refusal) = (true, .shown)

      case .extend:
        // A second one would spend another Extension, and the user expects more work time even once the lock lifts.
        (isOneAtATime, refusal) = (true, .shownAfterLock)

      case .report:
        // Tampering happens during a lock.
        (isOneAtATime, refusal) = (false, .onlyLogged("report not delivered"))

      case .standupNote:
        (isOneAtATime, refusal) = (false, .onlyLogged("stand-up note not sent"))

      case .setStopNote:
        // The Break lock is going up when a half-typed note is sent.
        (isOneAtATime, refusal) = (false, .onlyLogged("stop note not saved"))

      default:
        (isOneAtATime, refusal) = (false, .shown)
      }
    }
  }

  /// Called after an answer, or a `done` or an Extension under way, may have changed `screen` or `error`.
  public var onChange: (() -> Void)?
  /// Called with a refusal to show, after `onChange`, so a lock that just ended can't cover it.
  public var onRefusal: ((DaemonError) -> Void)?
  /// Called with a line about a refusal that isn't shown.
  public var onLog: ((String) -> Void)?
  private let daemon: DaemonClient
  private let clock: any MonotonicClock
  private var view = DaemonView()
  private var isPolling = false
  /// The one-at-a-time requests with no answer yet.
  private var waiting: [DaemonRequest] = []

  /// What the app shows now.
  public var screen: AppScreen {
    view.screen(at: clock.now, extensionPending: waiting.contains(.extend))
  }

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

  /// Sends `request`, unless it is a `done` or an Extension and the last one still waits for its answer.
  ///
  /// A refusal under a lock, or of a lock's answer other than an Extension, is only logged. So is a report's, a
  /// Stand-up note's or a Stop note's, whose answers never change `screen`.
  @discardableResult
  public func send(_ request: DaemonRequest) -> Task<Void, Never>? {
    let delivery = Delivery(of: request)
    if delivery.isOneAtATime {
      guard !waiting.contains(request) else {
        return nil
      }
      waiting.append(request)
      onChange?()
    }
    let answersLock = screen.lock != nil
    return Task {
      let answer = await daemon.send(request)
      waiting.removeAll { $0 == request }
      receive(answer, refusal: delivery.refusal, answersLock: answersLock)
    }
  }

  /// Moves the Break on screen from its review to its rest phase; the daemon has no part in it.
  public func startRest() {
    view.startRest()
    onChange?()
  }

  private func take(_ answer: DaemonResponse) {
    view.apply(answer, at: clock.now)
    onChange?()
  }

  private func receive(_ answer: DaemonResponse, refusal: Refusal, answersLock: Bool) {
    if case .onlyLogged(let problem) = refusal {
      if case .failure(let error) = answer { onLog?("\(problem): \(error.description)") }
      return
    }
    take(answer)
    guard case .failure(let error) = answer else {
      return
    }
    if screen.lock != nil || (answersLock && refusal != .shownAfterLock) {
      onLog?("refused on a lock: \(error.description)")
    } else {
      onRefusal?(error)
    }
  }

  deinit {
    // Requests under way keep the link until they end.
  }
}
