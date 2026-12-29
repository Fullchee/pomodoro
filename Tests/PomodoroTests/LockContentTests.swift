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

  internal static let startLock = screen(lines: ["Ready"], intentionDue: true, prefill: "Draft")

  internal let first = NSView()
  private let second = NSView()
  internal let standup: StandupPanel
  internal let timeline: DayTimeline
  internal let content: LockContent

  internal init() throws {
    let id = "LockContentTests.\(UUID())"
    standup = StandupPanel(
      note: StandupNote(file: FileManager.default.temporaryDirectory.appending(components: id, "standup.rtf"))
    )
    timeline = DayTimeline(daemon: DaemonClient(transport: NoDaemon()), clock: MachContinuousClock())
    content = LockContent(
      standup: standup,
      calendar: LocalCalendar(store: MemoryCalendarStore()),
      sources: [StubPickSource(.picks(["DEV-7 Fix login"]))],
      timeline: timeline,
      defaults: try #require(UserDefaults(suiteName: id))
    )
  }

  private static func screen(
    lines: [String] = ["Break", "4:59"],
    phase: BreakPhase? = nil,
    nextSection: LockScreen.NextSection? = nil,
    checkInDue: Bool = false,
    review: String? = nil,
    intentionDue: Bool = false,
    prefill: String? = nil,
    extendsBreak: Bool = false,
    extendTitle: String? = nil
  ) -> LockScreen {
    LockScreen(
      lines: lines,
      phase: phase,
      breakLeft: .seconds(299),
      nextSection: nextSection,
      checkInDue: checkInDue,
      review: review,
      intentionDue: intentionDue,
      prefill: prefill,
      extendsBreak: extendsBreak,
      extendTitle: extendTitle
    )
  }

  /// A Break lock in this phase with nothing left to answer but the Intention.
  internal static func breakLock(_ phase: BreakPhase) -> LockScreen {
    screen(phase: phase, intentionDue: phase == .intention)
  }

  internal func window(showing view: NSView) -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [], backing: .buffered, defer: true
    )
    window.isReleasedWhenClosed = false
    window.contentView = view
    return window
  }

  internal func typingField() throws -> NSTextField {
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
  internal func theReviewPhaseEndsWithARestButton() throws {
    var rests = 0
    content.onRest = { rests += 1 }
    content.fill([first, second])
    content.show(Self.screen(phase: .review))
    #expect(Set(["Copy for Slack", "Today", "Today's sessions"]).isSubset(of: first.visibleTexts))
    #expect(!second.visibleTexts.contains("Rest"))
    try first.click("Rest")
    #expect(rests == 1)
  }

  @Test
  internal func theRestPhaseShowsOnlyItsLinesAndTheStandupButton() {
    content.fill([first])
    let lines = ["3m", "A good time to stand up", "Water? Food? Toilet? Move?"]
    content.show(Self.screen(lines: [""] + lines, phase: .rest))
    #expect(first.visibleTexts.filter { !$0.isEmpty } == lines + ["Stand-up note"])
  }

  @Test
  internal func theStandupButtonBringsTheNoteBackAndPutsItAway() throws {
    content.fill([first])
    content.show(Self.screen(phase: .rest))
    try first.click("Stand-up note")
    content.show(Self.screen(phase: .rest))
    #expect(first.visibleTexts.contains("Copy for Slack"))
    #expect(!first.visibleTexts.contains("Today's sessions"))
    try first.click("Hide stand-up note")
    #expect(!first.visibleTexts.contains("Copy for Slack"))
  }

  @Test
  internal func theIntentionPhaseLeavesOutTheDayAndNote() {
    content.fill([first])
    content.show(Self.screen(phase: .intention, checkInDue: true, review: "Fix login", intentionDue: true))
    #expect(
      Set([Display.checkInPrompt, "Partly", "Set intention", "DEV-7 Fix login"]).isSubset(of: first.visibleTexts)
    )
    #expect(Set(["Rest", "Stand-up note", "Copy for Slack", "Today"]).isDisjoint(with: first.visibleTexts))
  }

  @Test
  internal func aNoteBeingTypedKeepsTheKeyboardWhenTheIntentionIsAskedFor() throws {
    let window = window(showing: first)
    content.fill([first])
    content.show(Self.screen(phase: .rest))
    try first.click("Stand-up note")
    #expect(window.firstResponder === standup.note.textView)
    content.show(Self.screen(phase: .intention, intentionDue: true))
    #expect(content.typingView === standup.note.textView)
    #expect(first.visibleTexts.contains("Copy for Slack"))
    content.show(nil)
    content.show(Self.screen(phase: .rest))
    #expect(!first.visibleTexts.contains("Copy for Slack"))
    #expect(content.typingView == nil)
  }

  @Test
  internal func aHalfTypedIntentionSurvivesMoreRest() throws {
    content.fill([first])
    content.show(Self.screen(phase: .intention, intentionDue: true, prefill: "Edit"))
    try typingField().stringValue = "Half typed"
    content.show(Self.screen(phase: .rest, prefill: "Edit"))
    content.show(Self.screen(phase: .intention, intentionDue: true, prefill: "Edit"))
    #expect(try typingField().stringValue == "Half typed")
  }

  @Test
  internal func aPickIsTypedIntoTheFocusedIntentionField() throws {
    let window = window(showing: first)
    defer { window.close() }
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
  internal func theDayTimelineStripesTheNextSectionWhileALockShows() {
    content.show(Self.screen(nextSection: LockScreen.NextSection(label: "Edit", task: "Ship", minutes: 25)))
    let blocks = timeline.layout?.blocks ?? []
    #expect(blocks.map { [$0.label, $0.task, $0.length] } == [["Edit", "Ship", "25min"]])
    #expect(blocks.map(\.kind) == [.upcoming])
    content.show(Self.screen())
    #expect(timeline.layout?.blocks.isEmpty == true)
  }

  @Test
  internal func aLiftSendsTheStandupNoteOnceAndLeavesNothingOpen() {
    var requests: [DaemonRequest] = []
    content.onRequest = { requests.append($0) }
    standup.note.textView.string = "Shipped it"
    content.show(nil)
    content.show(Self.screen())
    timeline.pointer(.press, at: 0)
    timeline.pointer(.release, at: 0)
    #expect(timeline.open != nil)
    #expect(requests.isEmpty)
    content.show(nil)
    content.show(nil)
    #expect(requests == [.standupNote("Shipped it")])
    #expect(timeline.layout == nil)
    #expect(timeline.open == nil)
  }

  @Test
  internal func aLockTakesTheStandupNoteFromItsOpenPanel() {
    standup.open()
    content.fill([first, second])
    #expect(!standup.panel.isVisible)
    #expect(standup.note.view.isDescendant(of: first))
  }
}
