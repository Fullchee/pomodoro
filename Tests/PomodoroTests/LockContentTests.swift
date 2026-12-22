import AppKit
import PomodoroCore
import Testing

@testable import Pomodoro

/// What the Break lock and Start lock show for each LockScreen, and what each answer asks the daemon for.
@MainActor
@Suite(.showsWindows)
internal struct LockContentTests {
  private struct NoDaemon: DaemonTransport {
    func send(_: Data) throws -> Data { throw CancellationError() }
  }

  private static let startLock = screen(lines: ["Ready"], intentionDue: true, prefill: "Draft")

  private let first = NSView()
  private let second = NSView()
  private let standup: StandupPanel
  private let content: LockContent

  internal init() throws {
    let id = "LockContentTests.\(UUID())"
    standup = StandupPanel(
      note: StandupNote(file: FileManager.default.temporaryDirectory.appending(components: id, "standup.rtf"))
    )
    content = LockContent(
      standup: standup,
      calendar: LocalCalendar(store: MemoryCalendarStore()),
      sources: [StubPickSource(.picks(["DEV-7 Fix login"]))],
      timeline: DayTimeline(daemon: DaemonClient(transport: NoDaemon()), clock: MachContinuousClock()),
      defaults: try #require(UserDefaults(suiteName: id))
    )
  }

  private static func screen(
    lines: [String] = ["Break", "4:59"],
    checkInDue: Bool = false,
    review: String? = nil,
    intentionDue: Bool = false,
    prefill: String? = nil,
    extendsBreak: Bool = false,
    extendTitle: String? = nil
  ) -> LockScreen {
    LockScreen(
      lines: lines,
      breakLeft: nil,
      checkInDue: checkInDue,
      review: review,
      intentionDue: intentionDue,
      prefill: prefill,
      extendsBreak: extendsBreak,
      extendTitle: extendTitle
    )
  }

  private func typingField() throws -> NSTextField {
    try #require(content.typingView as? NSTextField)
  }

  @Test
  internal func everyShieldShowsTheLinesAndCheckInButOnlyTheFirstShowsThePrompts() {
    content.fill([first, second])
    content.show(Self.screen(checkInDue: true, review: "Fix login", extendsBreak: true, extendTitle: "Add 30 min"))
    for shield in [first, second] {
      #expect(shield.visibleTexts.starts(with: ["Break", "4:59", "", "", Display.checkInPrompt]))
    }
    let prompts = ["Partly", Display.extendBreakTitle, "Add 30 min", "Copy for Slack", "Today", "Today's sessions"]
    #expect(Set(prompts).isSubset(of: first.visibleTexts))
    #expect(Set(prompts).isDisjoint(with: second.visibleTexts))
  }

  @Test
  internal func anAnsweredRowHidesAndAShorterScreenLeavesNoOldLine() {
    content.fill([first])
    content.show(Self.screen(lines: ["Break", "4:59", "Up next"], checkInDue: true, review: "Fix login"))
    content.show(Self.screen(lines: ["Break"]))
    let gone = ["4:59", "Up next", Display.checkInPrompt, "Partly", Display.extendBreakTitle]
    #expect(Set(gone).isDisjoint(with: first.visibleTexts))
  }

  @Test
  internal func shieldsRebuiltAfterAScreenChangeShowTheSameRowsAndTypedText() throws {
    content.fill([first])
    content.show(Self.screen(checkInDue: true, intentionDue: true))
    try typingField().stringValue = "Half typed"
    content.fill([second])
    #expect(Set(["Break", "4:59", Display.checkInPrompt, "Half typed"]).isSubset(of: second.visibleTexts))
    #expect(try typingField().isDescendant(of: second))
  }

  @Test
  internal func thePrefillSeedsTheIntentionOnlyWhenItsFieldAppears() throws {
    content.fill([first])
    content.show(Self.startLock)
    #expect(try typingField().stringValue == "Draft")
    try typingField().stringValue = "My own words"
    content.show(Self.startLock)
    #expect(try typingField().stringValue == "My own words")
    content.show(nil)
    #expect(content.typingView == nil)
    content.show(Self.startLock)
    #expect(try typingField().stringValue == "Draft")
  }

  @Test
  internal func picksShowOnlyWhileAnIntentionIsAskedFor() {
    content.fill([first])
    content.show(Self.startLock)
    #expect(first.visibleTexts.contains("DEV-7 Fix login"))
    content.show(Self.screen())
    #expect(content.typingView == nil)
    #expect(!first.visibleTexts.contains("DEV-7 Fix login"))
  }

  @Test
  internal func aPickIsTypedIntoTheFocusedIntentionField() throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [], backing: .buffered, defer: true
    )
    window.contentView = first
    content.fill([first])
    content.show(Self.startLock)
    try first.click("DEV-7 Fix login")
    #expect(try typingField().stringValue == "DEV-7 Fix login")
    let editor = try #require(try typingField().currentEditor())
    #expect(editor.selectedRange == NSRange(location: 15, length: 0))
  }

  @Test
  internal func everyAnswerComesOutAsARequest() throws {
    var requests: [DaemonRequest] = []
    content.onRequest = { requests.append($0) }
    content.fill([first, second])
    content.show(
      Self.screen(
        checkInDue: true, review: "Fix login", intentionDue: true, extendsBreak: true, extendTitle: "Add 30 min"
      )
    )
    let third = try #require(Display.checkInChoices.first { $0.score == 3 })
    try first.click(third.title)
    try second.click("Skip")
    try first.click("Partly")
    try first.click("Set intention")
    try typingField().stringValue = " Draft \n"
    try first.click("Set intention")
    try first.click(Display.extendBreakTitle)
    try first.click("Add 30 min")
    #expect(
      requests == [
        .checkIn(score: 3), .skipCheckIn, .review(.partly), .setIntention("Draft"), .extendBreak, .extend,
      ]
    )
  }

  @Test
  internal func aLockTakesTheStandupNoteFromItsOpenPanel() {
    standup.open()
    content.fill([first, second])
    #expect(!standup.panel.isVisible)
    #expect(standup.note.view.isDescendant(of: first))
  }
}
