import AppKit
import OSLog
import PomodoroCore

extension AppController {
  /// Hyper-K opens the Stand-up note mid-session, and closing it sends the note.
  internal func setUpStandupPanel() {
    lock.standup.onClose = { [weak self] in self?.sendStandupNote() }
    lock.standup.registerHotKey()
  }

  /// The daemon queues the Stand-up note for the Journal only if it changed.
  internal func sendStandupNote() {
    let note = lock.standup.note.textView.string
    Task {
      if case .failure(let error) = await daemon.send(.standupNote(note)) {
        log.error("stand-up note not sent: \(error.description, privacy: .public)")
      }
    }
  }
}
