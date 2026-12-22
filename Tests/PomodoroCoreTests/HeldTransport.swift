import Foundation
import Synchronization

@testable import PomodoroCore

/// Reaches the daemon at once, but keeps the next answer back until the test releases it.
internal final class HeldTransport: DaemonTransport {
  private struct State {
    var holdsNext = false
    var waiting: CheckedContinuation<Void, Never>?
  }

  private let transport: InProcessTransport
  private let state = Mutex(State())

  internal init(_ transport: InProcessTransport) {
    self.transport = transport
  }

  internal func send(_ request: Data) async -> Data {
    let answer = transport.send(request)
    let holds = state.withLock { state in
      defer { state.holdsNext = false }
      return state.holdsNext
    }
    if holds {
      await withCheckedContinuation { continuation in state.withLock { $0.waiting = continuation } }
    }
    return answer
  }

  internal func holdNext() {
    state.withLock { $0.holdsNext = true }
  }

  /// Returns once the daemon has given the answer that `holdNext` keeps back.
  internal func held() async {
    while state.withLock({ $0.waiting == nil }) {
      await Task.yield()
    }
  }

  internal func release() {
    let waiting = state.withLock { state in
      defer { state.waiting = nil }
      return state.waiting
    }
    waiting?.resume()
  }

  deinit {
    // A test releases every answer it holds.
  }
}
