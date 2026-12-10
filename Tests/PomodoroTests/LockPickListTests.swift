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

  private final class StubSearch: SearchablePickSource {
    let name = "Jira"
    let emptyMessage = "No open tickets"
    var isConnected = true
    var intentions = ["DEV-1 Mine"]
    var problem: TaskSourceError?
    var answer: Result<[String], TaskSourceError> = .success([])

    func search(_: String) throws(TaskSourceError) -> [String] {
      try answer.get()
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
  internal func withoutAConfigItSaysToConnect() {
    let source = StubSource()
    source.isConnected = false
    #expect(LockPickSection.message(for: source) == "Connect Todoist from the menu bar")
  }

  @Test
  internal func aFailedReadShowsWhy() {
    let source = StubSource()
    source.problem = .offline
    #expect(LockPickSection.message(for: source) == TaskSourceError.offline.description)
  }

  @Test
  internal func anEmptyListSaysSoAndAFullOneShowsNoMessage() {
    let source = StubSource()
    #expect(LockPickSection.message(for: source) == "Nothing due today")
    source.intentions = ["Write the report"]
    #expect(LockPickSection.message(for: source) == nil)
  }

  @Test
  internal func clickingAnItemFromTheSecondListPicksThatItem() throws {
    let jira = StubSource()
    jira.intentions = ["DEV-7 Fix login"]
    let todoist = StubSource()
    todoist.intentions = ["Write the report", "Call the bank"]
    let list = LockPickList(sources: [jira, todoist], defaults: try Self.defaults())
    var picked: [String] = []
    list.onPick = { picked.append($0) }
    list.refresh()
    let button = try #require(Self.buttons(in: list.view).first { $0.title == "Call the bank" })
    button.performClick(nil)
    #expect(picked == ["Call the bank"])
  }

  @Test
  internal func aFoldedListStaysFoldedOnTheNextLaunch() throws {
    let defaults = try Self.defaults()
    let jira = StubSource()
    jira.intentions = ["DEV-7 Fix login"]
    let first = LockPickList(sources: [jira], defaults: defaults)
    first.refresh()
    let heading = try #require(Self.buttons(in: first.view).first { $0.title.hasSuffix("Todoist") })
    heading.performClick(nil)
    let next = LockPickList(sources: [jira], defaults: defaults)
    #expect(next.sections[0].isFolded)
  }

  @Test
  internal func onlyASearchableSourceGetsASearchField() throws {
    let list = LockPickList(sources: [StubSearch(), StubSource()], defaults: try Self.defaults())
    #expect(list.sections.map { $0.searchField != nil } == [true, false])
  }

  @Test
  internal func aSearchShowsItsMatchesInPlaceOfTheList() async throws {
    let jira = StubSearch()
    jira.answer = .success(["DEV-9 Found it"])
    let list = LockPickList(sources: [jira], defaults: try Self.defaults())
    var picked: [String] = []
    list.onPick = { picked.append($0) }
    await list.sections[0].search("found")
    let titles = Self.buttons(in: list.view).map(\.title)
    #expect(titles.contains("DEV-9 Found it"))
    #expect(!titles.contains("DEV-1 Mine"))
    list.show(false)
    list.show(true)
    #expect(Self.buttons(in: list.view).map(\.title).contains("DEV-1 Mine"))
  }

  @Test
  internal func searchLinesSayWhatHappened() {
    let jira = StubSearch()
    #expect(LockPickSection.lines(for: jira, query: "", found: nil) == .picks(["DEV-1 Mine"]))
    #expect(LockPickSection.lines(for: jira, query: "x", found: nil) == .message("Searching…"))
    #expect(LockPickSection.lines(for: jira, query: "x", found: .success([])) == .message("No matches"))
    #expect(
      LockPickSection.lines(for: jira, query: "x", found: .failure(.offline))
        == .message(TaskSourceError.offline.description)
    )
    jira.isConnected = false
    #expect(LockPickSection.lines(for: jira, query: "x", found: nil) == .message("Connect Jira from the menu bar"))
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
