import Foundation
import PomodoroCore
import Synchronization

extension Activity {
  /// Attached, but neither active (no auto-start) nor idle long enough to rest a section.
  static let quiet = Activity(idleSeconds: 120, call: .none)
}

extension CallReading {
  static let zoom = CallReading(micInUse: true, cameraInUse: false, micApps: ["us.zoom.xos"])
}

/// A Mac whose wall clock follows the fake monotonic clock until a test moves it.
final class FakeHost: HostState {
  private struct State {
    var wallOffset: TimeInterval = 0
    var zone = "America/Toronto"
    var online = true
    var loggedIn = true
    var missing: Set<String> = []
  }

  static let epoch = Date(timeIntervalSince1970: 1_800_000_000)

  private let clock: FakeClock
  private let state = Mutex(State())

  init(clock: FakeClock) {
    self.clock = clock
  }

  var wallClock: Date {
    let offset = state.withLock { $0.wallOffset }
    return Self.epoch.addingTimeInterval(Double(clock.now.nanoseconds) / 1e9 + offset)
  }

  var timeZone: String { state.withLock { $0.zone } }
  var online: Bool { state.withLock { $0.online } }
  var userLoggedIn: Bool { state.withLock { $0.loggedIn } }

  func fileExists(_ path: String) -> Bool {
    state.withLock { !$0.missing.contains(path) }
  }

  func moveWallClock(by seconds: TimeInterval) {
    state.withLock { $0.wallOffset += seconds }
  }

  func setZone(_ zone: String) {
    state.withLock { $0.zone = zone }
  }

  func setLoggedIn(_ loggedIn: Bool) {
    state.withLock { $0.loggedIn = loggedIn }
  }

  func setOnline(_ online: Bool) {
    state.withLock { $0.online = online }
  }

  func remove(_ path: String) {
    _ = state.withLock { $0.missing.insert(path) }
  }

  func restore(_ path: String) {
    _ = state.withLock { $0.missing.remove(path) }
  }
}

/// Records each request and answers with a set status, or fails like a blocked network.
/// A route answers requests to one URL path with its own status and body.
final class FakeHTTP: HTTPClient {
  private struct State {
    var requests: [URLRequest] = []
    var status = 200
    var routes: [String: HTTPResponse] = [:]
    var offline = false
  }

  private let state = Mutex(State())

  var requests: [URLRequest] { state.withLock { $0.requests } }
  var urls: [String] { requests.compactMap { $0.url?.absoluteString } }

  func answer(_ status: Int) {
    state.withLock { $0.status = status }
  }

  func route(_ path: String, status: Int, body: String = "") {
    state.withLock { $0.routes[path] = HTTPResponse(status: status, body: Data(body.utf8)) }
  }

  func goOffline(_ offline: Bool = true) {
    state.withLock { $0.offline = offline }
  }

  /// Requests to one URL path, such as `/api/pomodoro/mac`.
  func requests(to path: String) -> [URLRequest] {
    requests.filter { $0.url?.path() == path }
  }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    try state.withLock {
      $0.requests.append(request)
      if $0.offline { throw URLError(.notConnectedToInternet) }
      return $0.routes[request.url?.path() ?? ""] ?? HTTPResponse(status: $0.status)
    }
  }
}
