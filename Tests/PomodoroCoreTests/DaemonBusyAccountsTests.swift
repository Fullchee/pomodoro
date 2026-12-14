import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonBusyAccountsTests {
  private let journalMeetingNow =
    #"{"status":"ok","busy":[{"start":"2027-01-15T07:30:00.000Z","end":"2027-01-15T08:30:00.000Z"}]}"#

  /// A daemon with the Journal busy now and Busy accounts set to the work account.
  private func workOnly() async throws -> Harness {
    let daemon = try await syncing(busy: journalMeetingNow)
    _ = await daemon.cli(.setBusyAccounts(["work@example.com"], password: "holder"))
    await daemon.service.deliver()
    return daemon
  }

  /// The app's poll with one event in `account`, from 5 minutes ago to 20 minutes from now.
  private func inEvent(_ account: String) -> Activity {
    let event = CalendarEvent(
      title: "Meeting",
      start: minutes(-5),
      end: minutes(20),
      isAllDay: false,
      showsAsFree: false,
      isDeclined: false,
      isCanceled: false,
      account: account
    )
    let local = BusyTimes(day: JournalDay.of(kMorning), events: [event])
    return Activity(idleSeconds: 0, call: .noCall, busy: local, events: [event])
  }

  private func autoStart(_ daemon: Harness, _ activity: Activity) async -> Status? {
    _ = await daemon.app(.setIntention("Code"))
    _ = await daemon.poll(activity)
    daemon.service.tick()
    return await daemon.status()
  }

  @Test
  internal func anEventInAnotherAccountAndTheJournalDoNotBlock() async throws {
    let daemon = try await workOnly()
    let status = await autoStart(daemon, inEvent("me@personal.example"))
    #expect(status?.phase == .working)
    #expect(status?.section?.minutes == Rules.defaultSectionMinutes)
  }

  @Test
  internal func anEventInABusyAccountBlocksIgnoringCase() async throws {
    let daemon = try await workOnly()
    #expect(await autoStart(daemon, inEvent("Work@Example.com"))?.phase == .idle)
  }

  @Test
  internal func noBusyAccountsCountsEveryCalendar() async throws {
    let daemon = try Harness()
    #expect(await autoStart(daemon, inEvent("me@personal.example"))?.phase == .idle)
  }

  @Test
  internal func busyAccountsNeedThePasswordAndAreSaved() async throws {
    let daemon = try await syncing()
    #expect(await daemon.cli(.setBusyAccounts(["work@example.com"], password: "guess")) == .failure(.wrongPassword))
    #expect(
      await daemon.cli(.setBusyAccounts([" work@example.com "], password: "holder"))
        == .settings(Rules(), meetingPatterns: [], busyAccounts: ["work@example.com"])
    )
    #expect(try daemon.store.loadConfig()?.busyAccounts == ["work@example.com"])
    #expect(daemon.log.all.contains(.busyAccountsSet(["work@example.com"])))
    #expect(await daemon.cli(.setBusyAccounts([" "], password: "holder")) == .failure(.emptyBusyAccount))
  }

  @Test
  internal func anEventFromAnAppWithoutAccountsStillDecodes() throws {
    let json = #"{"title":"Standup","start":0,"end":60}"#
    let event = try JSONDecoder().decode(BusyEvent.self, from: Data(json.utf8))
    #expect(event.account.isEmpty)
  }
}
