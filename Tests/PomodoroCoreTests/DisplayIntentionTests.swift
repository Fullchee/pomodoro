import PomodoroCore
import Testing

internal struct DisplayIntentionTests {
  @Test
  internal func aBreakPastItsTimeAsksForTheIntention() {
    #expect(
      Display.lockLines(label: "Email", outcome: .missed, remaining: .zero, holdsForIntention: true)
        == ["Break", "0:00", "Email", "Set your intention to end the break"])
  }

  @Test
  internal func aBreakStillRunningShowsTheOutcome() {
    #expect(
      Display.lockLines(label: "Email", outcome: .missed, remaining: .seconds(60), holdsForIntention: false)
        == ["Break", "1:00", "Email", "Section ran out of time"])
  }

  @Test
  internal func theReviewPromptNamesTheSection() {
    #expect(Display.reviewPrompt(label: "Email") == "Did you do it? Email")
  }
}
