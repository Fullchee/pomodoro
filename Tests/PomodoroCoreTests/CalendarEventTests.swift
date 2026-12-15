import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct CalendarEventTests {
  private static let meeting = CalendarEvent(
    title: "Standup",
    start: minutes(60),
    end: minutes(90),
    isAllDay: false,
    showsAsFree: false,
    isDeclined: false,
    isCanceled: false,
    account: kWorkAccount,
  )

  private static func with(_ change: (inout CalendarEvent) -> Void) -> CalendarEvent {
    var event = meeting
    change(&event)
    return event
  }

  @Test
  internal func aMeetingIsBusy() {
    #expect(Self.meeting.isBusy)
  }

  @Test
  internal func theWorkDomainMatchesIgnoringCase() {
    #expect(Self.with { $0.account = "Someone@Citylitics.com" }.isBusy)
  }

  @Test(arguments: [
    with { $0.isAllDay = true },
    with { $0.showsAsFree = true },
    with { $0.isDeclined = true },
    with { $0.isCanceled = true },
    with { $0.end = $0.start },
    with { $0.account = "me@gmail.com" },
    with { $0.account = "" },
  ])
  internal func isFree(event: CalendarEvent) {
    #expect(!event.isBusy)
  }
}
