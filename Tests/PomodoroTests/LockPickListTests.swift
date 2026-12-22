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
    var canSearch = false
    var lines: PickLines {
      didSet { onChange() }
    }
    var onChange: () -> Void = {
      // Replaced by the section under test.
    }
    var searched: [String] = []

    init(_ lines: PickLines) {
      self.lines = lines
    }

    func search(_ text: String) {
      searched.append(text)
    }

    deinit {
      // Holds only test values.
    }
  }

  private static func defaults() throws -> UserDefaults {
    let name = "LockPickListTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  private static func buttons(in view: NSView) -> [NSButton] {
    view.subviews.flatMap { child in (child as? NSButton).map { [$0] } ?? buttons(in: child) }
  }

  @Test
  internal func clickingAnItemFromTheSecondListPicksThatItem() throws {
    let jira = StubSource(.picks(["DEV-7 Fix login"]))
    let todoist = StubSource(.picks(["Write the report", "Call the bank"]))
    let list = LockPickList(sources: [jira, todoist], defaults: try Self.defaults())
    var picked: [String] = []
    list.onPick = { picked.append($0) }
    let button = try #require(Self.buttons(in: list.view).first { $0.title == "Call the bank" })
    button.performClick(nil)
    #expect(picked == ["Call the bank"])
  }

  @Test
  internal func aFoldedListStaysFoldedOnTheNextLaunch() throws {
    let defaults = try Self.defaults()
    let jira = StubSource(.picks(["DEV-7 Fix login"]))
    let first = LockPickList(sources: [jira], defaults: defaults)
    let heading = try #require(Self.buttons(in: first.view).first { $0.title.hasSuffix("Todoist") })
    heading.performClick(nil)
    let next = LockPickList(sources: [jira], defaults: defaults)
    #expect(next.sections[0].isFolded)
  }

  @Test
  internal func onlyASourceThatCanSearchShowsASearchField() throws {
    let jira = StubSource(.message("Connect Jira from the menu bar"))
    let list = LockPickList(sources: [jira], defaults: try Self.defaults())
    #expect(list.sections[0].searchField.isHidden)
    jira.canSearch = true
    jira.lines = .message("No open tickets")
    #expect(!list.sections[0].searchField.isHidden)
  }

  @Test
  internal func typingSearchesAndTheNextBreakStartsWithAnEmptySearch() throws {
    let jira = StubSource(.picks(["DEV-1 Mine"]))
    let list = LockPickList(sources: [jira], defaults: try Self.defaults())
    let section = list.sections[0]
    section.searchField.stringValue = "login"
    section.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    #expect(jira.searched == ["login"])
    list.show(false)
    list.show(true)
    #expect(jira.searched == ["login", ""])
    #expect(section.searchField.stringValue.isEmpty)
  }

  @Test
  internal func returnPicksOnlyATopMatch() throws {
    let jira = StubSource(.picks(["DEV-1 Mine"]))
    let list = LockPickList(sources: [jira], defaults: try Self.defaults())
    var picked: [String] = []
    list.onPick = { picked.append($0) }
    let field = list.sections[0].searchField
    jira.lines = .message("Searching…")
    field.sendAction(field.action, to: field.target)
    #expect(picked.isEmpty)
    jira.lines = .picks(["DEV-9 Found it", "DEV-8 Also"])
    field.sendAction(field.action, to: field.target)
    #expect(picked == ["DEV-9 Found it"])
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
