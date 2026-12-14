import PomodoroCore
import Testing

internal struct RulesTests {
  @Test
  internal func sectionCapIsFixedAtTenToFortyFive() {
    #expect(Rules.sectionMinutes == 10...45)
  }

  @Test
  internal func breakIsFixedAtFiveMinutes() {
    #expect(Rules.breakLength == .seconds(5 * 60))
    #expect(Rules.settingNames.allSatisfy { !$0.lowercased().contains("break") })
  }

  @Test
  internal func settingsDefaultToTheSpecTable() {
    let rules = Rules()
    #expect(
      [
        rules.warningMinutes, rules.strongWarningMinutes, rules.countdownSeconds, rules.callDelayCapMinutes,
        rules.checkInIntervalHours, rules.stormOrRainCapMinutes, rules.calendarGapMinutes,
        Rules.defaultSectionMinutes,
      ] == [5, 1, 10, 30, 2, 25, 5, 25])
  }
}
