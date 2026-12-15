import Foundation
import Testing

@testable import PomodoroCore

/// `minutes(360)` is 9:00 AM in Toronto.
@Suite
internal struct AgendaTests {
  private static func event(
    _ title: String,
    from start: Double,
    to end: Double,
    change: (inout CalendarEvent) -> Void = { _ in
      // A plain meeting.
    }
  ) -> CalendarEvent {
    var event = CalendarEvent(
      title: title,
      start: minutes(start),
      end: minutes(end),
      isAllDay: false,
      showsAsFree: false,
      isDeclined: false,
      isCanceled: false,
      account: kWorkAccount,
    )
    change(&event)
    return event
  }

  @Test
  internal func formatsTheClockWithoutAPaddedHour() {
    #expect(Agenda.clock(minutes(365)) == "9:05 AM")
    #expect(Agenda.clock(minutes(0)) == "3:00 AM")
  }

  @Test
  internal func listsAllDayEventsFirstThenByStart() {
    let events = [
      Self.event("Lunch", from: 510, to: 570),
      Self.event("Standup", from: 360, to: 390),
      Self.event("Holiday", from: -180, to: 1_260) { $0.isAllDay = true },
    ]
    #expect(
      Agenda.lines(events: events, now: minutes(0)).map(\.text)
        == ["All day Holiday", "9:00–9:30 AM Standup", "11:30 AM–12:30 PM Lunch"])
  }

  @Test
  internal func leavesOutDeclinedAndCanceledEvents() {
    let events = [
      Self.event("Declined", from: 360, to: 390) { $0.isDeclined = true },
      Self.event("Canceled", from: 360, to: 390) { $0.isCanceled = true },
      Self.event("Focus", from: 360, to: 390) { $0.showsAsFree = true },
    ]
    #expect(Agenda.lines(events: events, now: minutes(0)).map(\.text) == ["9:00–9:30 AM Focus"])
  }

  @Test
  internal func dimsTimedEventsThatEnded() {
    let events = [
      Self.event("Standup", from: 360, to: 390),
      Self.event("Lunch", from: 510, to: 570),
      Self.event("Holiday", from: -180, to: 300) { $0.isAllDay = true },
    ]
    #expect(Agenda.lines(events: events, now: minutes(400)).map(\.isPast) == [false, true, false])
  }

  @Test
  internal func hidesTimedEventsThatEndedAnHourAgo() {
    let events = [
      Self.event("Old", from: 360, to: 390),
      Self.event("Recent", from: 360, to: 391),
      Self.event("Holiday", from: -180, to: 300) { $0.isAllDay = true },
    ]
    #expect(
      Agenda.lines(events: events, now: minutes(450)).map(\.text)
        == ["All day Holiday", "9:00–9:31 AM Recent"])
  }

  @Test
  internal func carriesTheEventIdForDeleting() {
    let events = [Self.event("Standup", from: 360, to: 390) { $0.id = "abc" }]
    #expect(Agenda.lines(events: events, now: minutes(0)).map(\.id) == ["abc"])
  }

  @Test
  internal func namesUntitledEvents() {
    #expect(
      Agenda.lines(events: [Self.event("", from: 360, to: 390)], now: minutes(0)).map(\.text) == [
        "9:00–9:30 AM \(Agenda.untitled)"
      ])
  }
}
