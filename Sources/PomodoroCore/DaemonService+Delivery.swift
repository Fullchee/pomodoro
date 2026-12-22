import Foundation
import Synchronization

extension DaemonService {
  internal func deliverAlerts() async {
    let (pending, config) = mutate { state, _ in
      (state.alerts.takePending(), state.config.alerts)
    }
    var results: [(delivery: Delivery, sent: Bool)] = []
    for delivery in pending {
      guard let request = delivery.request(config) else { continue }
      let failure = await fetch(request).failure
      if let failure { log(.deliveryFailed(failure)) }
      results.append((delivery, sent: failure == nil))
    }
    mutate { state, moment in
      for blocked in state.alerts.finished(results, online: host.online) { tamper(blocked, at: moment, in: &state) }
    }
  }

  /// The answer, nil when there was none, and why the request failed, nil when it succeeded.
  ///
  /// Logs nothing: only the caller knows what a failure means.
  private func fetch(_ request: URLRequest) async -> (response: HTTPResponse?, failure: String?) {
    // The path holds the ntfy topic and the healthchecks UUID, which are secrets.
    let target = "\(request.httpMethod ?? "GET") \(request.url?.host() ?? "?")"
    do {
      let response = try await http.send(request)
      return (response, response.succeeded ? nil : "\(target) answered \(response.status)")
    } catch {
      return (nil, "\(target): \(error.localizedDescription)")
    }
  }

  /// One pass over the Journal: every call `JournalPass` finds due, in order, until one backs off.
  internal func syncJournal() async {
    let pass: (calls: [JournalCall], config: JournalConfig)? = mutate { state, moment in
      guard let config = state.config.journal else {
        return nil
      }
      let onBreak = if case .onBreak = state.timeline.state { true } else { false }
      let calls = state.journalPass.calls(state.journal, at: moment.now, wall: moment.wall, onBreak: onBreak)
      return (calls, config)
    }
    guard let pass else {
      return
    }
    for call in pass.calls {
      let (response, failure) = await fetch(call.request(pass.config))
      let step = mutate { state, moment in
        state.journalPass.finished(call, response, at: moment.now, queue: &state.saved.journal)
      }
      if step == .refused {
        log(.journalRefused("\(call) refused with 400"))
      } else if let failure {
        log(.journalFailed(failure))
      }
      if step == .backOff {
        return
      }
    }
  }
}
