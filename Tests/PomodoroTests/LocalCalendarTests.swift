import Foundation
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct LocalCalendarTests {
  private static let minute: TimeInterval = 60
  private static let hour: TimeInterval = 3_600
  /// 11 PM in Toronto on 2026-01-15, an hour before the Day ends.
  private static let now = Date(timeIntervalSince1970: 1_768_536_000)
  private static let standup = event("Standup", hoursFromNow: -2)
  private static let review = event("Review", hoursFromNow: -1)
  private static let tomorrow = event("Tomorrow", hoursFromNow: 2)

  private let store = MemoryCalendarStore()
  private let calendar: LocalCalendar

  internal init() {
    store.saved = [Self.standup]
    calendar = LocalCalendar(store: store)
    calendar.start()
  }

  private static func event(_ title: String, hoursFromNow hours: Double) -> CalendarEvent {
    let start = now + hours * hour
    return .fake(title, start: start, end: start + hour / 2)
  }

  private func titles(at now: Date = now) -> [String] {
    calendar.events(at: now).map(\.title)
  }

  @Test
  internal func eventsAreReadWithoutAskingForBusyTimesFirst() {
    store.saved = [Self.standup, Self.tomorrow]
    #expect(titles() == ["Standup"])
  }

  @Test
  internal func busyTimesAreReadWithoutAskingForEventsFirst() {
    let busy = calendar.busyTimes(at: Self.now)
    #expect(busy.source(at: Self.now) == .ok)
    #expect(busy.intervals(at: Self.now) == [BusyInterval(start: Self.standup.start, end: Self.standup.end)])
  }

  @Test
  internal func aReadLastsFiveMinutes() {
    #expect(titles() == ["Standup"])
    store.saved = [Self.review]
    #expect(titles(at: Self.now + 5 * Self.minute - 1) == ["Standup"])
    #expect(titles(at: Self.now + 5 * Self.minute) == ["Review"])
  }

  @Test
  internal func aNewDayIsReadAtMidnight() {
    store.saved = [Self.standup, Self.tomorrow]
    let midnight = Self.now + Self.hour
    #expect(titles(at: midnight - 1) == ["Standup"])
    #expect(titles(at: midnight) == ["Tomorrow"])
    #expect(calendar.busyTimes(at: midnight).day == "2026-01-16")
  }

  @Test
  internal func aChangedEventShowsAtOnce() {
    #expect(titles() == ["Standup"])
    store.change(to: [Self.review])
    #expect(titles() == ["Review"])
    #expect(calendar.busyTimes(at: Self.now).intervals(at: Self.now).map(\.start) == [Self.review.start])
  }

  @Test(arguments: [BusyTimes.Source.notAllowed, .unknown])
  internal func lostAccessEmptiesTheListAndSaysWhy(access: BusyTimes.Source) {
    #expect(titles() == ["Standup"])
    store.access = access
    let later = Self.now + 5 * Self.minute
    #expect(titles(at: later).isEmpty)
    #expect(calendar.busyTimes(at: later).source(at: later) == access)
    #expect(calendar.busyTimes(at: later).intervals(at: later).isEmpty)
  }

  @Test
  internal func anAddedEventShowsAtOnce() throws {
    #expect(titles() == ["Standup"])
    try calendar.add(#require(EventDraft(title: "Lunch", start: Self.now, minutes: 30)))
    #expect(titles() == ["Standup", "Lunch"])
  }

  @Test
  internal func aDeletedEventIsGoneAtOnce() throws {
    store.saved = [Self.standup, Self.review]
    #expect(titles() == ["Standup", "Review"])
    try calendar.remove(id: "Standup", now: Self.now)
    #expect(titles() == ["Review"])
  }

  @Test
  internal func withoutAccessNothingIsAddedOrDeleted() throws {
    let draft = try #require(EventDraft(title: "Lunch", start: Self.now, minutes: 30))
    store.access = .notAllowed
    #expect(throws: LocalCalendar.SaveError.noAccess) { try calendar.add(draft) }
    #expect(throws: LocalCalendar.SaveError.noAccess) { try calendar.remove(id: "Standup", now: Self.now) }
    #expect(store.saved == [Self.standup])
  }

  @Test
  internal func addingNeedsADefaultCalendar() throws {
    let draft = try #require(EventDraft(title: "Lunch", start: Self.now, minutes: 30))
    store.hasDefaultCalendar = false
    #expect(throws: LocalCalendar.SaveError.noDefaultCalendar) { try calendar.add(draft) }
    #expect(store.saved == [Self.standup])
  }

  @Test
  internal func onlyTodaysEventsCanBeDeleted() {
    store.saved = [Self.tomorrow]
    #expect(throws: LocalCalendar.SaveError.eventGone) { try calendar.remove(id: "Tomorrow", now: Self.now) }
    #expect(store.saved == [Self.tomorrow])
  }
}
