import Foundation

/// The rules of one Journal pass: which calls are due, what each answer means, and the back-off after a failure.
///
/// It also keeps the Journal's last answer for the Day timeline. An edit leaves the edit queue once it uploads,
/// which can be before the next Day read, so every edit also patches that answer.
internal struct JournalPass: Equatable, Sendable {
  /// What the pass does after one answer.
  internal enum Step: Equatable, Sendable {
    case next
    /// The Journal refused the call for good (400); it left the queue and the pass goes on.
    case refused
    /// No answer, or one worth retrying: the pass stops until `retry` has passed.
    case backOff
  }

  /// How often a Break re-reads the Day timeline from the Journal.
  internal static let dayRefresh = Duration.minutes(dayRefreshMinutes)
  /// After a Journal call fails, the next pass waits this long.
  internal static let retry = Duration.minutes(1)
  private static let dayRefreshMinutes = 5

  private var day: [DaySection] = []
  private var dayAskedAt: MonotonicInstant?
  private var retryAt: MonotonicInstant?

  private static func result(of response: HTTPResponse?) -> JournalSync.Result {
    switch response?.status {
    case let status? where HTTPResponse.successStatuses.contains(status):
      return .sent

    case HTTPResponse.badRequest:
      return .rejected

    default:
      return .retry
    }
  }

  /// Every call due now, in order; none while backing off.
  ///
  /// On a Break the Day timeline is read at most once per `dayRefresh`, last, so its answer holds this pass's uploads.
  internal mutating func calls(
    _ queue: JournalSync,
    at now: MonotonicInstant,
    wall: Date,
    onBreak: Bool
  ) -> [JournalCall] {
    if let retryAt, now < retryAt {
      return []
    }
    var calls = queue.due(at: wall)
    if onBreak, dayAskedAt.map({ now - $0 >= Self.dayRefresh }) ?? true {
      // The last answer stays until the next one arrives.
      dayAskedAt = now
      calls.append(.day(JournalDay.of(wall)))
    }
    return calls
  }

  /// Applies one answer, nil when the call got none, to the queue and the Day timeline.
  internal mutating func finished(
    _ call: JournalCall,
    _ response: HTTPResponse?,
    at now: MonotonicInstant,
    queue: inout JournalSync
  ) -> Step {
    let result = Self.result(of: response)
    if case .day(let day) = call {
      // The Day timeline is only for show, so a failed read never holds back uploads.
      if result == .sent, let answer = response.flatMap({ JournalCall.decodeDay($0.body, day: day) }) {
        self.day = answer.daySections
      }
      return .next
    }
    queue.finished(call, result)
    switch result {
    case .sent:
      return .next

    case .rejected:
      return .refused

    case .retry:
      retryAt = now + Self.retry
      return .backOff
    }
  }

  /// A new Journal connection is worth trying at once.
  internal mutating func retryNow() {
    retryAt = nil
  }

  /// Takes a section saved on the Day timeline; one that `JournalSync` refuses changes nothing.
  internal mutating func save(_ section: DaySection, now: Date, queue: inout JournalSync) throws(DaemonError) {
    let edit = try queue.save(section, now: now)
    day = SectionEdit.apply([edit], to: day)
  }

  /// Takes a section deleted on the Day timeline.
  internal mutating func delete(clientID: String, queue: inout JournalSync) {
    day = SectionEdit.apply([queue.delete(clientID: clientID)], to: day)
  }

  /// The Day timeline: the Work sessions that started on `day`, by start time.
  ///
  /// This Mac's copy wins over the Journal's answer, because it holds sections not yet uploaded and works offline.
  /// The edits waiting to upload win over both.
  internal func sections(_ queue: JournalSync, day: String) -> [DaySection] {
    let local = (queue.history + queue.sections).map(DaySection.init)
    return SectionEdit.apply(queue.edits, to: self.day + local)
      .filter { JournalDay.of($0.startedAt) == day }
  }
}
