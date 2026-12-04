import Foundation
import Testing

@testable import PomodoroCore

/// The calendar line in the status says why auto-start can't see today's events.
@Suite
internal struct DaemonCalendarStatusTests {
  @Test
  internal func withoutTheJournalTheCalendarIsNotSetUp() async throws {
    let daemon = try Harness()
    #expect(await daemon.poll(.quiet)?.calendar == .notSetUp)
  }

  @Test
  internal func beforeTheFirstReadTheCalendarIsUnknown() async throws {
    let daemon = try await syncing()
    #expect(await daemon.status()?.calendar == .unknown)
  }

  @Test(arguments: [
    (kEmptyCalendar, BusyTimes.Source.ok),
    (#"{"status":"not-connected"}"#, .notConnected),
    (#"{"status":"unreachable"}"#, .unreachable),
    ("<html>", .unreachable),
  ])
  internal func theJournalsAnswerReachesTheStatus(body: String, source: BusyTimes.Source) async throws {
    let daemon = try await syncing(busy: body)
    await daemon.service.deliver()
    #expect(await daemon.status()?.calendar == source)
  }

  @Test
  internal func anOfflineJournalMakesTheCalendarUnreachable() async throws {
    let daemon = try await syncing()
    daemon.http.goOffline(true)
    await daemon.service.deliver()
    #expect(await daemon.status()?.calendar == .unreachable)
  }

  @Test
  internal func calendarAccessOffShowsOverAMissingJournal() async throws {
    let daemon = try Harness()
    let local = BusyTimes(day: JournalDay.of(kMorning), source: .notAllowed)
    #expect(await daemon.poll(Activity(idleSeconds: 0, call: .noCall, busy: local))?.calendar == .notAllowed)
  }
}
