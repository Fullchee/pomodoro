import AppKit
import Foundation
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct LockPickListTests {
  private final class StubSource: PickSource {
    let name = "Todoist"
    let emptyMessage = "Nothing due today"
    var isConnected = true
    var intentions: [String] = []
    var problem: TaskSourceError?

    deinit {
      // Holds only test values.
    }
  }

  @Test
  internal func withoutAConfigItSaysToConnect() {
    let source = StubSource()
    source.isConnected = false
    #expect(LockPickList.message(for: source) == "Connect Todoist from the menu bar")
  }

  @Test
  internal func aFailedReadShowsWhy() {
    let source = StubSource()
    source.problem = .offline
    #expect(LockPickList.message(for: source) == TaskSourceError.offline.description)
  }

  @Test
  internal func anEmptyListSaysSoAndAFullOneShowsNoMessage() {
    let source = StubSource()
    #expect(LockPickList.message(for: source) == "Nothing due today")
    source.intentions = ["Write the report"]
    #expect(LockPickList.message(for: source) == nil)
  }

  @Test
  internal func clickingAnItemFromTheSecondListPicksThatItem() throws {
    let jira = StubSource()
    jira.intentions = ["DEV-7 Fix login"]
    let todoist = StubSource()
    todoist.intentions = ["Write the report", "Call the bank"]
    let list = LockPickList(sources: [jira, todoist])
    var picked: [String] = []
    list.onPick = { picked.append($0) }
    list.refresh()
    let buttons = list.view.subviews.compactMap { $0 as? NSButton }
    try #require(buttons.count == 3)
    buttons[2].performClick(nil)
    #expect(picked == ["Call the bank"])
  }

  @Test
  internal func choosingATicketTypesItIntoTheFocusedField() throws {
    let prompt = IntentionPrompt()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [], backing: .buffered, defer: true
    )
    window.contentView?.addSubview(prompt.intentionRow)
    prompt.choose("DEV-7 Fix login")
    #expect(prompt.field.stringValue == "DEV-7 Fix login")
    let editor = try #require(prompt.field.currentEditor() as? NSTextView)
    #expect(editor.selectedRange() == NSRange(location: 15, length: 0))
  }
}
