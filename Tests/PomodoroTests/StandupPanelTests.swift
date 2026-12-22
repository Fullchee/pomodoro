import AppKit
import Carbon.HIToolbox
import Foundation
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite(.showsWindows)
internal struct StandupPanelTests {
  private let file = FileManager.default.temporaryDirectory
    .appending(components: "standup-panel-tests-\(UUID().uuidString)", "standup.rtf")

  private static func key(_ code: Int, in window: NSWindow) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown,
        location: .zero,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: window.windowNumber,
        context: nil,
        characters: "",
        charactersIgnoringModifiers: "",
        isARepeat: false,
        keyCode: UInt16(code)
      )
    )
  }

  private func noteWith(_ text: String) -> StandupNote {
    let note = StandupNote(file: file)
    note.textView.insertText(text, replacementRange: NSRange(location: 0, length: 0))
    return note
  }

  @Test
  internal func opensTheWholeNoteWithTheCursorAtTheEnd() {
    let note = noteWith("• shipped\n• reviewed")
    let panel = StandupPanel(note: note)
    note.textView.setSelectedRange(NSRange(location: 0, length: 0))
    panel.open()
    defer { panel.close() }
    #expect(unsafe note.textView.window === panel.panel)
    #expect(note.textView.selectedRange() == NSRange(location: note.textView.string.utf16.count, length: 0))
  }

  @Test
  internal func escapeClosesThePanelAndSendsTheNote() throws {
    let panel = StandupPanel(note: noteWith("• shipped"))
    var requests: [DaemonRequest] = []
    panel.onRequest = { requests.append($0) }
    panel.open()
    #expect(panel.closeOnEscape(try Self.key(kVK_ANSI_A, in: panel.panel)) != nil)
    #expect(requests.isEmpty)
    #expect(panel.closeOnEscape(try Self.key(kVK_Escape, in: panel.panel)) == nil)
    #expect(!panel.panel.isVisible)
    #expect(requests == [.standupNote("• shipped")])
  }

  @Test
  internal func theShortcutClosesAnOpenPanel() {
    let panel = StandupPanel(note: noteWith(""))
    panel.toggle()
    #expect(panel.panel.isVisible)
    panel.toggle()
    #expect(!panel.panel.isVisible)
  }

  @Test
  internal func staysShutWhileALockShowsTheNote() {
    let note = noteWith("")
    let panel = StandupPanel(note: note)
    let lock = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
      styleMask: [],
      backing: .buffered,
      defer: false
    )
    lock.isReleasedWhenClosed = false
    lock.contentView?.addSubview(note.view)
    lock.orderFrontRegardless()
    defer { lock.orderOut(nil) }
    panel.toggle()
    #expect(!panel.panel.isVisible)
    #expect(unsafe note.view.window === lock)
  }
}
