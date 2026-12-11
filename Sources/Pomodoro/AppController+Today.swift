import AppKit
import OSLog
import PomodoroCore

extension AppController {
  /// The daemon re-reads the Journal every few minutes, so the lock asks for today's sections twice a minute.
  private static let todayRefresh = Duration.seconds(todayRefreshSeconds)
  private static let todayRefreshSeconds = 30

  /// Fills the Day timeline; `breakLeft` is nil on the start lock, which has no next section to stripe.
  internal func showToday(breakLeft: Duration?) {
    let breakEndsAt = breakLeft.map { Date().addingTimeInterval(Double($0.components.seconds)) }
    lock.day.upcoming = breakEndsAt.flatMap { end in status.flatMap { .init(after: $0, breakEndsAt: end) } }
    guard todayAskedAt.map({ clock.now - $0 >= Self.todayRefresh }) ?? true else {
      return
    }
    todayAskedAt = clock.now
    Task {
      if case .today(let sections) = await daemon.send(.today) { lock.day.sections = sections }
    }
  }

  /// Control-Option-S opens the Stand-up note mid-session, and closing it sends the note.
  internal func setUpStandupPanel() {
    lock.standup.onClose = { [weak self] in self?.sendStandupNote() }
    lock.standup.registerHotKey()
  }

  /// The next lock asks for today's sections at once.
  internal func lockLifted() {
    todayAskedAt = nil
    sendStandupNote()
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
