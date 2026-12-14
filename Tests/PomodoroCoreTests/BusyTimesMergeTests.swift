import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct BusyTimesMergeTests {
  private let today = "2027-01-15"
  private let early = BusyInterval(start: minutes(10), end: minutes(20))
  private let late = BusyInterval(start: minutes(60), end: minutes(90))

  @Test
  internal func keepsOnlyBusyEvents() {
    let meeting = CalendarEvent(
      title: "Standup",
      start: minutes(60),
      end: minutes(90),
      isAllDay: false,
      showsAsFree: false,
      isDeclined: false,
      isCanceled: false,
    )
    var holiday = meeting
    holiday.isAllDay = true
    #expect(BusyTimes(day: today, events: [meeting, holiday]) == BusyTimes(day: today, source: .ok, busy: [late]))
  }

  @Test
  internal func joinsTodaysStretchesFromBothCalendars() {
    let journal = BusyTimes(day: today, source: .ok, busy: [early])
    let local = BusyTimes(day: today, source: .ok, busy: [late])
    #expect(journal.merged(with: local, on: today) == BusyTimes(day: today, source: .ok, busy: [early, late]))
  }

  @Test
  internal func eitherCalendarReadMakesItOk() {
    let journal = BusyTimes(day: today, source: .notConnected)
    let local = BusyTimes(day: today, source: .ok, busy: [late])
    #expect(journal.merged(with: local, on: today) == BusyTimes(day: today, source: .ok, busy: [late]))
  }

  @Test
  internal func withNeitherReadTheFirstReasonShows() {
    let journal = BusyTimes(day: today, source: .unknown)
    let local = BusyTimes(day: today, source: .notAllowed)
    #expect(journal.merged(with: local, on: today) == BusyTimes(day: today, source: .notAllowed))
  }

  @Test
  internal func dropsAnotherDaysRead() {
    let journal = BusyTimes(day: "2027-01-14", source: .ok, busy: [early])
    let local = BusyTimes(day: today, source: .ok, busy: [late])
    #expect(journal.merged(with: local, on: today) == BusyTimes(day: today, source: .ok, busy: [late]))
  }

  @Test
  internal func noReadForTodayIsUnknown() {
    let stale = BusyTimes(day: "2027-01-14", source: .ok, busy: [early])
    #expect(stale.merged(with: stale, on: today) == BusyTimes(day: today, source: .unknown))
  }
}
