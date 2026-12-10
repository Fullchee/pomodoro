import Foundation
import Synchronization

extension DaemonService {
  internal func deliverAlerts() async {
    let (pending, config) = state.withLock { state in
      defer { state.outbox = [] }
      return (state.outbox, state.config.alerts)
    }
    var retry: [Delivery] = []
    var pingResults: [Bool] = []
    for delivery in pending {
      guard let request = delivery.request(config) else { continue }
      let sent = await send(request)
      switch delivery {
      case .push:
        if !sent { retry.append(delivery) }

      case .ping:
        pingResults.append(sent)

      case .pingStart:
        break
      }
    }
    state.withLock { state in
      state.outbox = Array((retry + state.outbox).suffix(Self.outboxLimit))
      for succeeded in pingResults {
        if let blocked = state.pings.result(succeeded: succeeded, online: host.online) { tamper(blocked, in: &state) }
      }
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

  /// One pass over the Journal: the busy times when due, then every queued call in order.
  ///
  /// A call with no answer, or a 401, 403 or 5xx, stops the pass and backs off.
  internal func syncJournal() async {
    let pass: (calls: [JournalCall], config: JournalConfig)? = state.withLock { state in
      let now = clock.now
      guard let config = state.config.journal, state.journalRetryAt.map({ now >= $0 }) ?? true else {
        return nil
      }
      let wall = host.wallClock
      var calls = state.journal.due(at: wall)
      let today = JournalDay.of(wall)
      if state.busy.day != today || state.busyCheckedAt.map({ now - $0 >= Self.busyRefresh }) ?? true {
        state.busyCheckedAt = now
        calls.insert(.busy(day: today), at: 0)
      }
      // Last, so the answer holds what this pass uploaded.
      let todayStale = state.journalToday.map { now - $0.askedAt >= Self.busyRefresh } ?? true
      if case .onBreak = state.timeline.state, todayStale {
        state.journalToday = (state.journalToday?.sections ?? [], now)
        calls.append(.day(today))
      }
      return (calls, config)
    }
    guard let pass else {
      return
    }
    for call in pass.calls {
      let response = await fetch(call.request(pass.config))
      let keepGoing = state.withLock { state in
        finished(call, response, in: &state)
      }
      if !keepGoing {
        return
      }
    }
  }

  /// Applies one Journal answer; false when the pass should stop and retry later.
  private func finished(_ call: JournalCall, _ response: HTTPResponse?, in state: inout State) -> Bool {
    let result = result(of: response)
    if case .day(let day) = call {
      // The timeline is only for show, so a failure never holds back uploads.
      if result == .sent, let answer = response.flatMap({ JournalCall.decodeDay($0.body, day: day) }) {
        state.journalToday?.sections = answer.daySections
      }
      return true
    }
    if case .busy(let day) = call {
      updateBusy(day: day, result: result, response: response, in: &state)
    }
    if result == .rejected { log(.journalRefused("\(call) refused with 400")) }
    state.journal.finished(call, result)
    saveJournal(state)
    guard result == .retry else {
      return true
    }
    state.journalRetryAt = clock.now + Self.journalRetry
    return false
  }

  private func result(of response: HTTPResponse?) -> JournalSync.Result {
    switch response?.status {
    case nil:
      return .retry

    case let status? where HTTPResponse.successStatuses.contains(status):
      return .sent

    case HTTPResponse.badRequest:
      return .rejected

    default:
      return .retry
    }
  }

  private func updateBusy(day: String, result: JournalSync.Result, response: HTTPResponse?, in state: inout State) {
    switch result {
    case .sent:
      state.busy =
        response.flatMap { JournalCall.decodeBusy($0.body, day: day) } ?? BusyTimes(day: day, source: .unreachable)

    case .rejected, .retry:
      // The offline default: no event. Keep busy times read earlier today.
      if state.busy.day != day { state.busy = BusyTimes(day: day, source: .unreachable) }
    }
  }
}
