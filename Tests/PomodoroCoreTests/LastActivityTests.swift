import Foundation
import Testing

@testable import PomodoroCore

/// Every report here arrives at `seconds(100)` on the monotonic clock and `kMorning` on the wall clock.
@Suite
internal struct LastActivityTests {
  private static let patterns = ["sprint planning"]

  private func reported(
    idleSeconds: Int = 0, call: CallReading = .noCall, events: [CalendarEvent] = []
  ) -> LastActivity {
    let busy = BusyTimes(day: JournalDay.of(kMorning), events: events)
    var last = LastActivity()
    last.take(Activity(idleSeconds: idleSeconds, call: call, busy: busy), at: seconds(100))
    return last
  }

  private func event(from start: Double, to end: Double) -> CalendarEvent {
    CalendarEvent(
      title: "Sprint planning",
      start: minutes(start),
      end: minutes(end),
      isAllDay: false,
      showsAsFree: false,
      isDeclined: false,
      isCanceled: false,
      account: kWorkAccount
    )
  }

  private func reading(_ last: LastActivity, at now: Int, slept: Duration = .zero) -> MacReading {
    let wall = kMorning.addingTimeInterval(Double(now - 100))
    return last.reading(at: seconds(now), wall: wall, slept: slept, meetingPatterns: Self.patterns)
  }

  @Test
  internal func withNoReportOnlyTheSleepIsKnown() {
    let last = LastActivity()
    #expect(reading(last, at: 100, slept: .seconds(60)) == MacReading(now: seconds(100), slept: .seconds(60)))
    #expect(last.busy == .unread)
    #expect(last.call(at: seconds(100)) == nil)
    #expect(last.autoStartMinutes(at: seconds(100), wall: kMorning, base: 25, gapMinutes: 10) == nil)
  }

  @Test
  internal func aCallCountsForFiveSeconds() {
    let last = reported(call: .zoom)
    #expect(reading(last, at: 105).inCall)
    #expect(last.call(at: seconds(105)) == .zoom)
    #expect(!reading(last, at: 106).inCall)
    #expect(last.call(at: seconds(106)) == nil)
  }

  @Test
  internal func idleTimeIsMeasuredFromTheReportsArrival() {
    let last = reported(idleSeconds: 30)
    #expect(reading(last, at: 104).idleSince == seconds(70))
    #expect(reading(last, at: 106).idleSince == nil)
  }

  @Test
  internal func aHeldMeetingNeedsAFreshReport() {
    let last = reported(events: [event(from: -5, to: 20)])
    #expect(reading(last, at: 105).heldMeetingDay == "2027-01-15")
    #expect(reading(last, at: 106).heldMeetingDay == nil)
  }

  @Test
  internal func theCalendarOutlivesTheApp() {
    let last = reported(events: [event(from: 10, to: 20)])
    #expect(reading(last, at: 400).nextEventAt == seconds(700))
    #expect(last.busy.source(at: minutes(5)) == .ok)
  }

  @Test
  internal func autoStartNeedsAFreshReportWithRecentInput() {
    let minutesAt = { (last: LastActivity, now: Int) in
      last.autoStartMinutes(at: seconds(now), wall: kMorning, base: 25, gapMinutes: 10)
    }
    #expect(minutesAt(reported(idleSeconds: 59), 105) == 25)
    #expect(minutesAt(reported(idleSeconds: 60), 105) == nil)
    #expect(minutesAt(reported(idleSeconds: 59), 106) == nil)
    #expect(minutesAt(reported(events: [event(from: 25, to: 60)]), 105) == 15)
  }

  @Test
  internal func aNewReportReplacesTheLast() {
    var last = reported(call: .zoom, events: [event(from: 10, to: 20)])
    last.take(.quiet, at: seconds(200))
    #expect(reading(last, at: 200) == MacReading(now: seconds(200), idleSince: seconds(80)))
  }
}
