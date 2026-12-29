import Testing

@testable import PomodoroCore

/// The five-minute Break after "Draft" in a two-section plan, seen by the app second by second.
internal struct BreakPhaseTests {
  private static let extensionTitle = "Add 30 min (2 left today)"

  private var daemonView = DaemonView()

  internal init() throws {
    var status = try draftPlanStatus(at: 20)
    status.checkInDue = true
    status.reviewDue = true
    status.canExtend = true
    status.extensionsLeft = 2
    daemonView.apply(.status(status), at: at(0))
  }

  private func lock(after seconds: Int) throws -> LockScreen {
    try #require(daemonView.screen(at: at(0) + .seconds(seconds), extensionPending: false).lock)
  }

  @Test(
    arguments: [
      (0, BreakPhase.review), (119, .review), (120, .rest), (239, .rest), (240, .intention), (900, .intention),
    ]
  )
  internal func timeAloneMovesTheBreakThroughItsPhases(seconds: Int, phase: BreakPhase) throws {
    #expect(try lock(after: seconds).phase == phase)
  }

  @Test
  internal func theReviewPhaseAsksForTheCheckInAndReviewOnly() throws {
    let lock = try lock(after: 0)
    #expect(lock.checkInDue)
    #expect(lock.review == "Draft")
    #expect(!lock.intentionDue)
    #expect(!lock.extendsBreak)
    #expect(lock.extendTitle == nil)
  }

  @Test
  internal func theRestPhaseShowsOnlyTheTimeLeftOneSuggestionAndTheBodyCheck() throws {
    let lock = try lock(after: 120)
    #expect(lock.lines == ["", "3m", "A good time to stand up", "Water? Food? Toilet? Move?"])
    #expect(!lock.checkInDue)
    #expect(lock.review == nil)
    #expect(!lock.intentionDue)
    #expect(!lock.extendsBreak)
    #expect(lock.extendTitle == nil)
  }

  @Test
  internal func theIntentionPhaseOffersBothExtensionsAndCarriesWhatIsUnanswered() throws {
    let lock = try lock(after: 240)
    #expect(lock.intentionDue)
    #expect(lock.prefill == "Edit")
    #expect(lock.extendsBreak)
    #expect(lock.extendTitle == Self.extensionTitle)
    #expect(lock.checkInDue)
    #expect(lock.review == "Draft")
  }

  @Test
  internal mutating func pressingRestSkipsTheReviewButNotTheIntention() throws {
    daemonView.startRest()
    #expect(try lock(after: 1).phase == .rest)
    #expect(try lock(after: 240).phase == .intention)
  }

  @Test
  internal mutating func addingTimeInTheLastMinuteGoesBackToRest() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 20), at: at(0))
    _ = timeline.catchUp(MacReading(now: at(20)))
    _ = try timeline.extendBreak(at: at(24.5))
    daemonView.apply(.status(Status(timeline, at: at(24.5))), at: at(0))
    #expect(try lock(after: 0).phase == .rest)
  }

  @Test
  internal mutating func theNextBreakStartsWithItsReviewAndAnotherSuggestion() throws {
    daemonView.startRest()
    daemonView.apply(.status(try draftPlanStatus(at: 21)), at: at(0))
    #expect(try lock(after: 0).lines[2] == "A good time to stand up")
    var suggestions: [String] = []
    for _ in 1...3 {
      daemonView.apply(.status(try draftPlanStatus(at: 5)), at: at(0))
      daemonView.apply(.status(try draftPlanStatus(at: 20)), at: at(0))
      #expect(try lock(after: 0).phase == .review)
      suggestions.append(try lock(after: 120).lines[2])
    }
    #expect(
      suggestions == ["A good time to look outside", "A good time to drink some water", "A good time to stand up"]
    )
  }
}
