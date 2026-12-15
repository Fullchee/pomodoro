import Foundation

/// The Journal's last answer for the Day timeline, and when it was asked for.
///
/// An edit leaves the edit queue once it uploads, which can be before the next Journal read,
/// so every edit also patches the cached answer: an uploaded edit outlives a stale answer.
internal struct JournalDayCache: Equatable, Sendable {
  private var journal: [DaySection] = []
  private var askedAt: MonotonicInstant?

  /// True when the Journal was never asked, or was last asked at least `DaemonService.busyRefresh` ago.
  internal func needsRefresh(at now: MonotonicInstant) -> Bool {
    askedAt.map { now - $0 >= DaemonService.busyRefresh } ?? true
  }

  /// Stamps the ask; the last answer stays until the next one arrives.
  internal mutating func asked(at now: MonotonicInstant) {
    askedAt = now
  }

  internal mutating func answered(_ sections: [DaySection]) {
    journal = sections
  }

  internal mutating func edited(_ edit: SectionEdit) {
    journal = SectionEdit.apply([edit], to: journal)
  }

  /// The Day timeline for `day`: the answer, then this Mac's sections, then the edits still waiting to upload.
  internal func sections(local: [FinishedSection], edits: [SectionEdit], day: String) -> [DaySection] {
    SectionEdit.apply(edits, to: DaySection.merge(journal: journal, local: local, day: day))
      .filter { JournalDay.of($0.startedAt) == day }
  }
}
