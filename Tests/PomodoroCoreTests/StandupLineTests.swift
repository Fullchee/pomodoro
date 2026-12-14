import Testing

@testable import PomodoroCore

@Suite
internal struct StandupLineTests {
  @Test
  internal func readsBulletLevelFromLeadingTabs() {
    #expect(StandupLine("shipped the fix") == StandupLine(level: 0, text: "shipped the fix"))
    #expect(StandupLine("• shipped") == StandupLine(level: 1, text: "shipped"))
    #expect(StandupLine("\t\t• reviewed") == StandupLine(level: 3, text: "reviewed"))
  }

  @Test
  internal func storesTheLineItRead() {
    for line in ["plain", "• top", "\t• nested", "\tindented plain"] {
      #expect(StandupLine(line).stored == line)
    }
  }

  @Test
  internal func continuesABulletButEndsTheListOnAnEmptyOne() {
    #expect(StandupLine("\t• nested").nextPrefix == "\t• ")
    #expect(StandupLine("\t• ").nextPrefix == nil)
    #expect(StandupLine("plain").nextPrefix == nil)
  }

  @Test
  internal func turnsATypedDashOrAsteriskIntoABullet() {
    #expect(StandupLine("- ").convertingTypedBullet == StandupLine(level: 1, text: ""))
    #expect(StandupLine("* done").convertingTypedBullet == StandupLine(level: 1, text: "done"))
    #expect(StandupLine("-done").convertingTypedBullet == nil)
    #expect(StandupLine("• - done").convertingTypedBullet == nil)
  }

  @Test
  internal func indentsOnlyBulletsAndOutdentsTheTopLevelToPlainText() {
    #expect(StandupLine("• a").indented(by: 1)?.stored == "\t• a")
    #expect(StandupLine("\t• a").indented(by: -1)?.stored == "• a")
    #expect(StandupLine("• a").indented(by: -1)?.stored == "a")
    #expect(StandupLine("a").indented(by: 1) == nil)
  }
}
