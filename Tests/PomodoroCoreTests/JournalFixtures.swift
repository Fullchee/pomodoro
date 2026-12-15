import Foundation
import Testing

@testable import PomodoroCore

internal let kJournalConfig: JournalConfig = {
  guard let baseURL = URL(string: "https://journal.example.dev") else {
    preconditionFailure("the fixture URL is a valid URL")
  }
  return JournalConfig(baseURL: baseURL, device: "mac", clientID: "id.access", clientSecret: "shh")
}()

private let kMorningSeconds: TimeInterval = 1_800_000_000

private let kSecondsPerMinute: Double = 60

/// A Mac Calendar account in the busy domain.
internal let kWorkAccount = "work\(Rules.busyAccountDomain)"

/// 2027-01-15T08:00:00Z, 03:00 in Toronto.
internal let kMorning = Date(timeIntervalSince1970: kMorningSeconds)

/// A busy event in the work account, `start` to `end` minutes after `kMorning`.
internal func workEvent(_ title: String, from start: Double, to end: Double) -> CalendarEvent {
  CalendarEvent(
    title: title,
    start: minutes(start),
    end: minutes(end),
    isAllDay: false,
    showsAsFree: false,
    isDeclined: false,
    isCanceled: false,
    account: kWorkAccount
  )
}

internal func minutes(_ count: Double) -> Date {
  minutes(count, after: kMorning)
}

internal func minutes(_ count: Double, after date: Date) -> Date {
  date.addingTimeInterval(count * kSecondsPerMinute)
}
