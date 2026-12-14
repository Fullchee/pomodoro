import AppKit
import Foundation
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct StandupNoteTests {
  private let file = FileManager.default.temporaryDirectory
    .appending(components: "standup-tests-\(UUID().uuidString)", "standup.rtf")

  private static func type(_ text: String, into note: StandupNote) {
    for character in text {
      note.textView.insertText(String(character), replacementRange: note.textView.selectedRange())
    }
  }

  @Test
  internal func turnsATypedDashIntoABullet() {
    let note = StandupNote(file: file)
    Self.type("- shipped", into: note)
    #expect(note.textView.string == "• shipped")
  }

  @Test
  internal func returnContinuesTheListAndReturnOnAnEmptyBulletEndsIt() {
    let note = StandupNote(file: file)
    Self.type("- one", into: note)
    note.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    #expect(note.textView.string == "• one\n• ")
    note.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    #expect(note.textView.string == "• one\n")
  }

  @Test
  internal func tabNestsABulletAndShiftTabTakesItBack() {
    let note = StandupNote(file: file)
    Self.type("- one", into: note)
    note.textView.doCommand(by: #selector(NSResponder.insertTab(_:)))
    #expect(note.textView.string == "\t• one")
    note.textView.doCommand(by: #selector(NSResponder.insertBacktab(_:)))
    #expect(note.textView.string == "• one")
  }

  @Test
  internal func boldsTheSelection() throws {
    let note = StandupNote(file: file)
    Self.type("big win", into: note)
    note.textView.setSelectedRange(NSRange(location: 0, length: 3))
    note.toggleBold(nil)
    let text = note.textView.attributedString()
    let font = try #require(unsafe text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
    #expect(font.fontDescriptor.symbolicTraits.contains(.bold))
  }

  @Test
  internal func keepsTheNoteForTheNextLaunch() {
    Self.type("- shipped", into: StandupNote(file: file))
    #expect(StandupNote(file: file).textView.string == "• shipped")
  }
}
