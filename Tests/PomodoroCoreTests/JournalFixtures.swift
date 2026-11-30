import Foundation
import Testing

@testable import PomodoroCore

internal let kJournalConfig = JournalConfig(
  baseURL: URL(string: "https://journal.example.dev")!,
  device: "mac",
  clientID: "id.access",
  clientSecret: "shh"
)

private let kMorningSeconds: TimeInterval = 1_800_000_000

private let kSecondsPerMinute: Double = 60

/// 2027-01-15T08:00:00Z, 03:00 in Toronto.
internal let kMorning = Date(timeIntervalSince1970: kMorningSeconds)

internal func minutes(_ count: Double) -> Date {
  minutes(count, after: kMorning)
}

internal func minutes(_ count: Double, after date: Date) -> Date {
  date.addingTimeInterval(count * kSecondsPerMinute)
}
