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

  /// An opened note stays through the Intention phase, so typing in it isn't cut off; a lift puts it away.
  internal func show(_ screen: LockScreen?) {
    shown = screen
    if screen == nil { isOpened = false }
    draw()
  }

  private func draw() {
    button.isHidden = shown?.phase != .rest
    button.title = isOpened ? "Hide stand-up note" : "Stand-up note"
    noteHolder.isHidden = shown?.showsDay == false && !isOpened
  }

  @objc
  private func toggle(_: NSButton) {
    isOpened.toggle()
    draw()
    if isOpened { note.focus() }
  }

  deinit {
    // Holds views that AppKit releases.
  }
}
