import Foundation
import PomodoroCore
import Synchronization

/// A Mac whose wall clock follows the fake monotonic clock until a test moves it.
internal final class FakeHost: HostState {
  private struct State {
    var wallOffset: TimeInterval = 0
    var zone = "America/Toronto"
    var online = true
    var loggedIn = true
    var missing: Set<String> = []
  }

  private static let epochSeconds: TimeInterval = 1_800_000_000

  private static let nanosecondsPerSecond = 1e9

  internal static let epoch = Date(timeIntervalSince1970: epochSeconds)

  private let clock: FakeClock

  private let state = Mutex(State())

  internal var wallClock: Date {
    let offset = state.withLock { $0.wallOffset }
    return Self.epoch.addingTimeInterval(Double(clock.now.nanoseconds) / Self.nanosecondsPerSecond + offset)
  }

  internal var timeZone: String { state.withLock { $0.zone } }

  internal var online: Bool { state.withLock { $0.online } }

  internal var userLoggedIn: Bool { state.withLock { $0.loggedIn } }

  internal init(clock: FakeClock) {
    self.clock = clock
  }

  internal func fileExists(_ path: String) -> Bool {
    state.withLock { !$0.missing.contains(path) }
  }

  internal func moveWallClock(by seconds: TimeInterval) {
    state.withLock { $0.wallOffset += seconds }
  }

  internal func setZone(_ zone: String) {
    state.withLock { $0.zone = zone }
  }

  internal func setLoggedIn(_ loggedIn: Bool) {
    state.withLock { $0.loggedIn = loggedIn }
  }

  internal func setOnline(_ online: Bool) {
    state.withLock { $0.online = online }
  }

  internal func remove(_ path: String) {
    _ = state.withLock { $0.missing.insert(path) }
  }

  internal func restore(_ path: String) {
    _ = state.withLock { $0.missing.remove(path) }
  }

  deinit {
    // Nothing to release: the host only holds in-memory state.
  }
}
