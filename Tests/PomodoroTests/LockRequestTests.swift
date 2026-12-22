import AppKit
import PomodoroCore
import Testing

@testable import Pomodoro

/// What each answer on the Break lock asks the daemon for.
@MainActor
@Suite
internal struct LockRequestTests {
  private static func click(_ title: String, in view: NSView) throws {
    let button = try #require(buttons(in: view).first { $0.title == title })
    button.performClick(nil)
  }

  private static func buttons(in view: NSView) -> [NSButton] {
    view.subviews.flatMap { child in (child as? NSButton).map { [$0] } ?? buttons(in: child) }
  }

  @Test
  internal func theCheckInRowSendsAScoreOrASkip() throws {
    let picker = CheckInPicker()
    var requests: [DaemonRequest] = []
    picker.onRequest = { requests.append($0) }
    let row = picker.makeRow()
    let third = try #require(Display.checkInChoices.first { $0.score == 3 })
    try Self.click(third.title, in: row)
    try Self.click("Skip", in: row)
    #expect(requests == [.checkIn(score: 3), .skipCheckIn])
  }

  @Test
  internal func theIntentionPromptSendsReviewsIntentionsAndBothExtendButtons() throws {
    let prompt = IntentionPrompt()
    var requests: [DaemonRequest] = []
    prompt.onRequest = { requests.append($0) }
    try Self.click("Partly", in: prompt.reviewRow)
    try Self.click("Set intention", in: prompt.intentionRow)
    prompt.field.stringValue = " Draft \n"
    try Self.click("Set intention", in: prompt.intentionRow)
    try Self.click(Display.extendBreakTitle, in: prompt.extendRow)
    // The Extension's button has no title until a lock screen gives it one.
    try Self.click("", in: prompt.extendRow)
    #expect(requests == [.review(.partly), .setIntention("Draft"), .extendBreak, .extend])
  }
}
