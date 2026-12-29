import AppKit
import PomodoroCore

/// The Stand-up note on the lock, and the button that brings it back in the rest phase.
@MainActor
internal final class LockStandupRow: NSObject {
  private let note: StandupNote
  private lazy var button = NSButton(title: "", target: self, action: #selector(toggle(_:)))
  /// Hidden in place of the note's own view, which `StandupPanel` also shows.
  private var noteHolder = NSView()
  private var shown: LockScreen?
  private var isOpened = false
  /// A note being typed when the review runs out stays until typing pauses.
  private var showsNote: Bool { shown?.showsDay != false || isOpened || note.isMidTyping }

  internal init(note: StandupNote) {
    self.note = note
    super.init()
  }

  /// Takes the note's view for a new shield.
  internal func makeView() -> NSView {
    noteHolder = LockRows.column([note.view])
    draw()
    return LockRows.column([button, noteHolder])
  }

  /// An opened note stays through the Intention phase until it's hidden or the lock lifts.
  internal func show(_ screen: LockScreen?) {
    shown = screen
    if screen == nil { isOpened = false }
    draw()
  }

  /// Hides the note in the phases after the review, even mid-typing.
  internal func putAway() {
    isOpened = false
    note.typedAt = nil
    draw()
  }

  private func draw() {
    button.isHidden = shown?.phase != .rest && !isOpened
    button.title = showsNote ? "Hide stand-up note" : "Stand-up note"
    noteHolder.isHidden = !showsNote
  }

  @objc
  private func toggle(_: NSButton) {
    guard !showsNote else {
      putAway()
      return
    }
    isOpened = true
    draw()
    note.focus()
  }

  deinit {
    // Holds views that AppKit releases.
  }
}
