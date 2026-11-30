import Foundation
import PomodoroCore
import Synchronization

/// Records each request and answers with a set status, or fails like a blocked network.
///
/// A route answers requests to one URL path with its own status and body.
internal final class FakeHTTP: HTTPClient {
  private struct State {
    var requests: [URLRequest] = []
    var status = 200
    var routes: [String: HTTPResponse] = [:]
    var offline = false
  }

  private let state = Mutex(State())

  internal var requests: [URLRequest] { state.withLock { $0.requests } }
  internal var urls: [String] { requests.compactMap { $0.url?.absoluteString } }

  internal func answer(_ status: Int) {
    state.withLock { $0.status = status }
  }

  internal func route(_ path: String, status: Int, body: String) {
    state.withLock { $0.routes[path] = HTTPResponse(status: status, body: Data(body.utf8)) }
  }

  internal func goOffline(_ offline: Bool) {
    state.withLock { $0.offline = offline }
  }

  /// Requests to one URL path, such as `/api/pomodoro/mac`.
  internal func requests(to path: String) -> [URLRequest] {
    requests.filter { $0.url?.path() == path }
  }

  internal func send(_ request: URLRequest) throws -> HTTPResponse {
    try state.withLock { current in
      current.requests.append(request)
      if current.offline { throw URLError(.notConnectedToInternet) }
      return current.routes[request.url?.path() ?? ""] ?? HTTPResponse(status: current.status)
    }
  }

  deinit {
    // Nothing to release: the fake only holds in-memory requests.
  }
}
