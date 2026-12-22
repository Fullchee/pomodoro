import AppKit
import PomodoroCore

extension AppController {
  /// Hyper-K opens the Stand-up note mid-session, and closing it sends the note.
  internal func setUpStandupPanel() {
    standup.onClose = { [weak self] in self?.sendStandupNote() }
    standup.registerHotKey()
  }

  internal func sendStandupNote() {
    link.send(.standupNote(standup.note.textView.string))
  }
}
