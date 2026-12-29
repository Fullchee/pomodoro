import AppKit
import Foundation
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct LockPickListTests {
  private static func defaults() throws -> UserDefaults {
    let name = "LockPickListTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  @Test
  internal func clickingAnItemFromTheSecondListPicksThatItem() throws {
    let jira = StubPickSource(.picks(["DEV-7 Fix login"]))
    let todoist = StubPickSource(.picks(["Write the report", "Call the bank"]))
    let list = LockPickList(sources: [jira, todoist], defaults: try Self.defaults())
    var picked: [String] = []
    list.onPick = { picked.append($0) }
    let button = try #require(list.view.buttons.first { $0.title == "Call the bank" })
    button.performClick(nil)
    #expect(picked == ["Call the bank"])
  }

  @Test
  internal func aFoldedListStaysFoldedOnTheNextLaunch() throws {
    let defaults = try Self.defaults()
    let jira = StubPickSource(.picks(["DEV-7 Fix login"]))
    let first = LockPickList(sources: [jira], defaults: defaults)
    let heading = try #require(first.view.buttons.first { $0.title.hasSuffix("Todoist") })
    heading.performClick(nil)
    let next = LockPickList(sources: [jira], defaults: defaults)
    #expect(next.sections[0].isFolded)
  }

  @Test
  internal func onlyASourceThatCanSearchShowsASearchField() throws {
    let jira = StubPickSource(.message("Not connected yet. The menu bar has Connect Jira…"))
    let list = LockPickList(sources: [jira], defaults: try Self.defaults())
    #expect(list.sections[0].searchField.isHidden)
    jira.canSearch = true
    jira.lines = .message("No open tickets")
    #expect(!list.sections[0].searchField.isHidden)
  }

  @Test
  internal func typingSearchesAndTheNextBreakStartsWithAnEmptySearch() throws {
    let jira = StubPickSource(.picks(["DEV-1 Mine"]))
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
    let jira = StubPickSource(.picks(["DEV-1 Mine"]))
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
}
