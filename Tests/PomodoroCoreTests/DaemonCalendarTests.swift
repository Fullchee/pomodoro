import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonCalendarTests {
  private func event(from start: Double, to end: Double, account: String = kWorkAccount) -> CalendarEvent {
    CalendarEvent(
      title: "Meeting",
      start: minutes(start),
      end: minutes(end),
      isAllDay: false,
      showsAsFree: false,
      isDeclined: false,
      isCanceled: false,
      account: account
    )
  }

  private func macCalendar(_ events: CalendarEvent...) -> Activity {
    Activity(idleSeconds: 0, call: .noCall, busy: BusyTimes(day: JournalDay.of(kMorning), events: events))
  }

  private func autoStart(_ daemon: Harness, _ activity: Activity) async -> Status? {
    _ = await daemon.app(.setIntention("Code"))
    _ = await daemon.poll(activity)
    daemon.service.tick()
    return await daemon.status()
  }

  @Test
  internal func aWorkEventBlocksAutoStart() async throws {
    let daemon = try Harness()
    #expect(await autoStart(daemon, macCalendar(event(from: -30, to: 30)))?.phase == .idle)
  }

  @Test
  internal func aPersonalEventDoesNotBlockAutoStart() async throws {
    let daemon = try Harness()
    let status = await autoStart(daemon, macCalendar(event(from: -30, to: 30, account: "me@gmail.com")))
    #expect(status?.section?.minutes == Rules.defaultSectionMinutes)
  }

  @Test
  internal func clipsBeforeTheNextWorkEvent() async throws {
    let daemon = try Harness()
    #expect(await autoStart(daemon, macCalendar(event(from: 25, to: 60)))?.section?.minutes == 15)
  }

  @Test
  internal func aFarEventLeavesTheDefault() async throws {
    let daemon = try Harness()
    let status = await autoStart(daemon, macCalendar(event(from: 120, to: 180)))
    #expect(status?.section?.minutes == 25)
    #expect(status?.calendar == .ok)
  }

  @Test
  internal func aManualSectionEndsSoItsBreakEndsBeforeTheNextEvent() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Code"))
    _ = await daemon.poll(macCalendar(event(from: 25, to: 60)))
    #expect(await daemon.status()?.remainingSeconds == 15 * 60)
  }

  @Test
  internal func theJournalIsNeverAskedForBusyTimes() async throws {
    let daemon = try await syncing()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: "/api/plan/busy/mac").isEmpty)
  }

  @Test
  internal func beforeTheFirstReadTheCalendarIsUnknown() async throws {
    let daemon = try Harness()
    #expect(await daemon.status()?.calendar == .unknown)
  }

  @Test
  internal func yesterdaysReadLeavesTheCalendarUnknown() async throws {
    let daemon = try Harness()
    let yesterday = BusyTimes(day: "2027-01-14", events: [event(from: 120, to: 180)])
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall, busy: yesterday))
    #expect(await daemon.status()?.calendar == .unknown)
  }

  @Test
  internal func withoutCalendarAccessAutoStartAssumesNoEvent() async throws {
    let daemon = try Harness()
    let local = BusyTimes(day: JournalDay.of(kMorning), source: .notAllowed)
    let status = await autoStart(daemon, Activity(idleSeconds: 0, call: .noCall, busy: local))
    #expect(status?.section?.minutes == 25)
    #expect(status?.calendar == .notAllowed)
  }

  @Test
  internal func contextListsTheWorkEvents() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(macCalendar(event(from: 25, to: 60), event(from: 90, to: 120, account: "me@gmail.com")))
    guard case .context(let context) = await daemon.cli(.context) else {
      Issue.record("expected a context")
      return
    }
    #expect(context.calendar == .ok)
    #expect(context.busy.count == 1)
  }

  @Test
  internal func aPollFromAnAppWithoutCalendarStillAttaches() throws {
    let json = #"{"idleSeconds":3,"call":{"micInUse":false,"cameraInUse":false,"micApps":[]}}"#
    let activity = try JSONDecoder().decode(Activity.self, from: Data(json.utf8))
    #expect(activity == Activity(idleSeconds: 3, call: .noCall))
  }
}
