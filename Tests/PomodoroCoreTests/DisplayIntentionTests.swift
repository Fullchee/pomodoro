import PomodoroCore
import Testing

internal struct DisplayIntentionTests {
  @Test
  internal func aBreakPastItsTimeAsksForTheIntention() {
    #expect(
      Display.lockLines(label: "Email", remaining: .zero, holdsForIntention: true)
        == ["Break", "0m", "Email", "Set your intention to end the break"])
  }

  @Test
  internal func aBreakStillRunningShowsOnlyTheTimeAndLabel() {
    #expect(
      Display.lockLines(label: "Email", remaining: .seconds(59), holdsForIntention: false)
        == ["Break", "1m", "Email"])
  }

  @Test
  internal func theReviewPromptNamesTheSection() {
    #expect(Display.reviewPrompt(label: "Email") == "Did you do it? Email")
  }
}
