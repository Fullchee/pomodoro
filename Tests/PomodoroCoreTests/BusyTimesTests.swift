import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct BusyTimesTests {
  private let busy = BusyTimes(
    day: "2027-01-15",
    source: .ok,
    busy: [
      BusyInterval(start: minutes(-120), end: minutes(-60)),
      BusyInterval(start: minutes(60), end: minutes(90)),
    ]
  )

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
      account: kWorkAccount
    )
    var personal = meeting
    personal.account = "me@gmail.com"
    let late = BusyInterval(start: minutes(60), end: minutes(90))
    #expect(
      BusyTimes(day: "2027-01-15", events: [meeting, personal])
        == BusyTimes(day: "2027-01-15", source: .ok, busy: [late]))
  }

  @Test
  internal func noEventNowRunsTheBase() {
    #expect(busy.autoStartMinutes(at: kMorning, base: 25, gapMinutes: 5) == 25)
  }

  @Test
  internal func anEventNowBlocksAutoStart() {
    #expect(busy.autoStartMinutes(at: minutes(70), base: 25, gapMinutes: 5) == nil)
  }

  @Test
  internal func clipsToEndBeforeTheNextEvent() {
    #expect(busy.autoStartMinutes(at: minutes(40), base: 25, gapMinutes: 5) == 15)
  }

  @Test
  internal func tooCloseToAnEventForTheShortestSection() {
    #expect(busy.autoStartMinutes(at: minutes(46), base: 25, gapMinutes: 5) == nil)
  }

  @Test
  internal func anotherDaysTimesMeanNoEvent() {
    let stale = BusyTimes(day: "2027-01-14", source: .ok, busy: [BusyInterval(start: minutes(-1), end: minutes(60))])
    #expect(stale.autoStartMinutes(at: kMorning, base: 20, gapMinutes: 5) == 20)
  }

  @Test
  internal func nextStartSkipsPastAndRunningEvents() {
    #expect(busy.nextStart(after: minutes(-90)) == minutes(60))
  }

  @Test
  internal func anotherDaysTimesHaveNoNextStart() {
    let stale = BusyTimes(day: "2027-01-14", source: .ok, busy: [BusyInterval(start: minutes(10), end: minutes(60))])
    #expect(stale.nextStart(after: kMorning) == nil)
  }
}
