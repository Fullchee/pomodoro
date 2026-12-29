import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct CheckInZoneTests {
  @Test(arguments: [
    (1, CheckInZone.storm), (2, .storm), (3, .rain), (4, .rain), (5, .cloud), (6, .cloud), (7, .sun), (8, .sun),
  ])
  internal func scoreGivesTheZone(score: Int, zone: CheckInZone) {
    #expect(CheckInZone(score: score) == zone)
  }

  @Test(arguments: [0, 9, -1])
  internal func outOfRangeHasNoZone(score: Int) {
    #expect(CheckInZone(score: score) == nil)
  }

  @Test
  internal func onlyStormAndRainAreStormOrRain() {
    #expect(CheckInZone.allCases.filter(\.isStormOrRain) == [.storm, .rain])
    #expect(CheckInZone.cloud.title == "Cloud")
  }

  @Test
  internal func theCapLowersButNeverRaises() throws {
    #expect(Rules().maxSectionMinutes(zone: nil) == 45)
    #expect(Rules().maxSectionMinutes(zone: .sun) == 45)
    #expect(Rules().maxSectionMinutes(zone: .rain) == 25)
    let generous = try Rules().setting("stormOrRainCapMinutes", to: 45)
    #expect(generous.maxSectionMinutes(zone: .storm) == 45)
  }
}
