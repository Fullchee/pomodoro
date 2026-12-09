import AppKit
import Foundation
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct LockPickListTests {
  private func config() throws -> JiraConfig {
    JiraConfig(site: try #require(URL(string: "https://example.atlassian.net")), email: "me@example.com", token: "t")
  }

  @Test
  internal func withoutAConfigItSaysToConnect() {
    #expect(LockPickList.message(config: nil, tickets: [], problem: nil) == "Connect Jira from the menu bar")
  }

  @Test
  internal func aFailedReadShowsWhy() throws {
    let message = LockPickList.message(config: try config(), tickets: [], problem: .offline)
    #expect(message == TaskSourceError.offline.description)
  }

  @Test
  internal func ticketsListWithoutAMessage() throws {
    let tickets = [JiraTicket(key: "DEV-7", summary: "Fix login")]
    #expect(LockPickList.message(config: try config(), tickets: tickets, problem: nil) == nil)
    #expect(LockPickList.message(config: try config(), tickets: [], problem: nil) == "No open tickets")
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
