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
      results.append((delivery, sent: await send(request)))
    }
    mutate { state, moment in
      for blocked in state.alerts.finished(results, online: host.online) { tamper(blocked, at: moment, in: &state) }
    }
  }

  private func send(_ request: URLRequest) async -> Bool {
    await fetch(request)?.succeeded ?? false
  }

  /// nil when the request never got an answer.
  ///
  /// Logs every failure.
  private func fetch(_ request: URLRequest) async -> HTTPResponse? {
    // The path holds the ntfy topic and the healthchecks UUID, which are secrets.
    let target = "\(request.httpMethod ?? "GET") \(request.url?.host() ?? "?")"
    do {
      let response = try await http.send(request)
      if !response.succeeded { log(.deliveryFailed("\(target) answered \(response.status)")) }
      return response
    } catch {
      log(.deliveryFailed("\(target): \(error.localizedDescription)"))
      return nil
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
      let response = await fetch(call.request(pass.config))
      let step = mutate { state, moment in
        state.journalPass.finished(call, response, at: moment.now, queue: &state.saved.journal)
      }
      switch step {
      case .next:
        break

      case .refused:
        log(.journalRefused("\(call) refused with 400"))

      case .backOff:
        return
      }
    }
  }
}
