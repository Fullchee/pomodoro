import Foundation
import PomodoroCore
import Testing

/// Toronto, January: UTC-5.
private func toronto(_ text: String) throws -> Date {
  try Date("\(text)-05:00", strategy: .iso8601)
}

internal struct WorkDayTests {
  @Test(arguments: [
    ("2027-01-15T09:00:00", true),
    ("2027-01-15T16:59:00", true),
    ("2027-01-15T08:59:00", false),
    ("2027-01-15T17:00:00", false),
    ("2027-01-16T10:00:00", false),
    ("2027-01-17T10:00:00", false),
    ("2027-01-18T10:00:00", true),
  ])
  internal func workHoursAreWeekdaysNineToFiveInToronto(time: String, isWorkHours: Bool) throws {
    #expect(Rules().isWorkHours(at: try toronto(time)) == isWorkHours)
  }

  @Test(arguments: [
    ("workDayEndHour", 25, SettingsError.pastMidnight("workDayEndHour")),
    ("workDayStartHour", 17, .outOfOrder(earlier: "workDayStartHour", later: "workDayEndHour")),
  ])
  internal func refusesABrokenWorkDay(name: String, value: Int, error: SettingsError) {
    #expect(throws: error) { try Rules().setting(name, to: value) }
  }

  @Test
  internal func settingsSavedBeforeNewerOnesStillLoad() throws {
    var saved = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(Rules())) as? [String: Int])
    saved["workDayStartHour"] = nil
    saved["workDayEndHour"] = nil
    saved["stormOrRainExtraBreakMinutes"] = nil
    let rules = try JSONDecoder().decode(Rules.self, from: JSONSerialization.data(withJSONObject: saved))
    #expect(rules == Rules())
  }

  @Test
  internal func everySavedSettingLoads() throws {
    var changed = Rules()
    for (offset, name) in Rules.settingNames.enumerated() {
      changed = try changed.setting(name, to: try #require(changed.value(of: name)) + offset % 2)
    }
    let rules = try JSONDecoder().decode(Rules.self, from: JSONEncoder().encode(changed))
    #expect(rules == changed)
  }
}
