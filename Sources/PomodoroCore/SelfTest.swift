import CoreGraphics

/// Checks that the lock would hold: every screen covered by a lock window, and the key tap on.
///
/// Call `lockStarted` and `lockWillLift` around each real lock. Any failure is tamper trigger 7.
@preconcurrency
@MainActor
public final class SelfTest {
  /// How long the invisible shields stay up before they are checked.
  private static let wait = Duration.seconds(1)

  /// Called with what failed, once for each check that fails.
  public var onFailure: (([SelfTestFailure]) -> Void)?
  /// What failed in the last check, or an empty list when the lock holds.
  public private(set) var failures: [SelfTestFailure] = []
  private let lock: any CheckedLock
  private let sleep: @MainActor (Duration) async -> Void
  private var underWay: Task<[SelfTestFailure], Never>?
  private var timesRaised = 0
  /// Whether the run under way still owes its callers a check.
  private var needsCheck = false

  /// A self-test that has checked nothing yet; `sleep` is replaced only in tests.
  @preconcurrency
  public init(
    lock: any CheckedLock,
    sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
  ) {
    self.lock = lock
    self.sleep = sleep
  }

  /// Raises invisible shields for a second, then checks them; during a real lock, checks that lock at once.
  ///
  /// A run that overlaps another raises new shields, and both tasks end with the newest shields' failures.
  @discardableResult
  public func run() -> Task<[SelfTestFailure], Never> {
    guard !lock.isLocked else {
      check()
      return Task { [failures] in failures }
    }
    lock.raiseTestShields()
    timesRaised += 1
    needsCheck = true
    let run = underWay ?? Task { await finish() }
    underWay = run
    return run
  }

  /// A real lock is up: reports a tap that didn't start, and clears an earlier tap failure when it did.
  public func lockStarted() {
    failures.removeAll { $0 == .tapOff }
    guard !lock.tapEnabled else {
      return
    }
    failures.append(.tapOff)
    onFailure?([.tapOff])
  }

  /// A real lock is about to go: a run under way checks it now, since its own shields are gone.
  public func lockWillLift() {
    if needsCheck { check() }
  }

  private func finish() async -> [SelfTestFailure] {
    var checking: Int
    repeat {
      checking = timesRaised
      await sleep(Self.wait)
    } while checking != timesRaised
    underWay = nil
    if needsCheck {
      check()
      // A lock that started mid-run replaced the test shields with its own.
      if !lock.isLocked { lock.removeTestShields() }
    }
    return failures
  }

  private func check() {
    needsCheck = false
    let shields = lock.shields
    failures = lock.screens.isEmpty ? [.noScreens] : []
    for (index, screen) in lock.screens.enumerated() where !shields.contains(where: { $0.contains(screen) }) {
      failures.append(.screenUncovered(index: index))
    }
    if !lock.tapEnabled { failures.append(.tapOff) }
    if !failures.isEmpty { onFailure?(failures) }
  }

  deinit {
    // A run under way keeps the self-test until it ends.
  }
}
