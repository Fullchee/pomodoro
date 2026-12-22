import AppKit
import PomodoroCore

extension AppController {
  /// Hyper-K opens the Stand-up note mid-session, and closing it sends the note.
  internal func setUpStandupPanel() {
    lock.standup.onClose = { [weak self] in self?.sendStandupNote() }
    lock.standup.registerHotKey()
  }

  internal func sendStandupNote() {
    link.send(.standupNote(lock.standup.note.textView.string))
  }
}
