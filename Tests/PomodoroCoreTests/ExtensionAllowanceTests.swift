import Foundation
import Testing

@testable import PomodoroCore

/// Toronto, January: UTC-5.
private func toronto(_ text: String) throws -> Date {
  try Date("\(text)-05:00", strategy: .iso8601)
}

private func spent(_ count: Int, at text: String) throws -> ExtensionAllowance {
  var allowance = ExtensionAllowance()
  for _ in 0..<count { allowance.spend(at: try toronto(text)) }
  return allowance
}

internal struct ExtensionAllowanceTests {
  @Test(arguments: [
    // Friday 10:00, none spent.
    (0, "2027-01-15T10:00:00", false, nil),
    (2, "2027-01-15T10:00:00", false, nil),
    (3, "2027-01-15T10:00:00", false, DaemonError.noExtensionsLeft),
    (0, "2027-01-15T10:00:00", true, .notWorking),
    (0, "2027-01-15T08:59:00", false, .outsideWorkHours(startHour: 9, endHour: 17)),
    (0, "2027-01-15T17:00:00", false, .outsideWorkHours(startHour: 9, endHour: 17)),
    // Saturday.
    (0, "2027-01-16T10:00:00", false, .outsideWorkHours(startHour: 9, endHour: 17)),
  ])
  internal func refusesOnlyIdleTimelinesOffHoursAndAFourthExtension(
    spentCount: Int,
    time: String,
    timelineIdle: Bool,
    refusal: DaemonError?
  ) throws {
    let allowance = try spent(spentCount, at: "2027-01-15T09:30:00")
    #expect(allowance.refusal(at: try toronto(time), rules: Rules(), timelineIdle: timelineIdle) == refusal)
  }

  @Test
  internal func spendingCountsDownFromThreeADay() throws {
    #expect(try spent(0, at: "2027-01-15T10:00:00").left(at: try toronto("2027-01-15T10:00:00")) == 3)
    #expect(try spent(2, at: "2027-01-15T10:00:00").left(at: try toronto("2027-01-15T16:00:00")) == 1)
  }

  @Test
  internal func aNewJournalDayStartsTheCountAgain() throws {
    let allowance = try spent(3, at: "2027-01-15T10:00:00")
    let monday = try toronto("2027-01-18T10:00:00")
    #expect(allowance.left(at: monday) == 3)
    #expect(allowance.refusal(at: monday, rules: Rules(), timelineIdle: false) == nil)
  }

  @Test
  internal func movingTheClockBackLeavesNone() throws {
    let allowance = try spent(1, at: "2027-01-18T10:00:00")
    let earlierDay = try toronto("2027-01-15T10:00:00")
    #expect(allowance.left(at: earlierDay) == 0)
    #expect(allowance.refusal(at: earlierDay, rules: Rules(), timelineIdle: false) == .noExtensionsLeft)
  }

  @Test
  internal func aJournalSyncSavedWithAnExtensionCountStillDecodes() throws {
    var saved = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(JournalSync())) as? [String: Any]
    )
    saved["extensionsOnDay"] = ["day": "2027-01-15", "count": 2]
    let sync = try JSONDecoder().decode(JournalSync.self, from: JSONSerialization.data(withJSONObject: saved))
    #expect(sync.extensions.left(at: try toronto("2027-01-15T10:00:00")) == 1)
  }
}
