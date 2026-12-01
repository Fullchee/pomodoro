import PomodoroCore
import Testing

internal struct SettingsTests {
  @Test
  internal func everySettingHasAName() {
    #expect(Rules.settingNames.count == 14)
    #expect(Rules.settingNames.allSatisfy { Rules().value(of: $0) != nil })
  }

  @Test
  internal func defaultsAreValid() throws {
    try Rules().validate()
  }

  @Test
  internal func changesOneSetting() throws {
    let changed = try Rules().setting("shortBreakMinutes", to: 7)
    #expect(changed.shortBreakMinutes == 7)
    #expect(changed.value(of: "shortBreakMinutes") == 7)
  }

  @Test
  internal func unknownNameHasNoValue() {
    #expect(Rules().value(of: "sectionMinutes") == nil)
  }

  @Test
  internal func theSectionCapIsNotASetting() {
    #expect(throws: SettingsError.unknown("sectionMinutes")) { try Rules().setting("sectionMinutes", to: 90) }
  }

  @Test(arguments: [
    ("longBreakMinutes", 0, SettingsError.notPositive("longBreakMinutes")),
    ("shortBreakMaxSectionMinutes", 50, .outOfSectionRange("shortBreakMaxSectionMinutes")),
    ("stormOrRainCapMinutes", 5, .outOfSectionRange("stormOrRainCapMinutes")),
    ("strongWarningMinutes", 5, .outOfOrder(earlier: "strongWarningMinutes", later: "warningMinutes")),
    ("countdownSeconds", 60, .outOfOrder(earlier: "countdownSeconds", later: "strongWarningMinutes")),
    ("tamperPenaltyMinutes", 31, .outOfOrder(earlier: "tamperPenaltyMinutes", later: "tamperPenaltyCapMinutes")),
  ])
  internal func refusesABrokenRule(name: String, value: Int, error: SettingsError) {
    #expect(throws: error) { try Rules().setting(name, to: value) }
  }

  @Test(arguments: [
    (SettingsError.unknown("x"), "No setting named x."),
    (.notPositive("a"), "a must be at least 1."),
    (.outOfSectionRange("a"), "a must be 10-45, the fixed section range."),
    (.outOfOrder(earlier: "a", later: "b"), "a must be less than b."),
    (.pastMidnight("a"), "a must be at most 24, midnight."),
  ])
  internal func errorsNameTheRule(error: SettingsError, prefix: String) {
    #expect(error.description.hasPrefix(prefix))
  }
}
