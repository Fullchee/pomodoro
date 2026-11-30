import PomodoroCore
import Testing

internal struct RulesTests {
  @Test
  internal func sectionCapIsFixedAtTenToFortyFive() {
    #expect(Rules.sectionMinutes == 10...45)
  }

  @Test(arguments: [(10, 5), (30, 5), (31, 10), (45, 10)])
  internal func breakLengthDependsOnSectionLength(sectionMinutes: Int, breakMinutes: Int) {
    #expect(Rules().breakLength(afterSectionMinutes: sectionMinutes) == .seconds(60 * breakMinutes))
  }

  @Test
  internal func settingsDefaultToTheSpecTable() {
    let rules = Rules()
    #expect(
      [
        rules.warningMinutes, rules.strongWarningMinutes, rules.countdownSeconds, rules.callDelayCapMinutes,
        rules.checkInIntervalHours, rules.stormOrRainCapMinutes, rules.tamperPenaltyMinutes,
        rules.tamperPenaltyCapMinutes, rules.calendarGapMinutes, Rules.defaultSectionMinutes,
      ] == [5, 1, 10, 30, 2, 25, 5, 30, 5, 25])
  }
}
