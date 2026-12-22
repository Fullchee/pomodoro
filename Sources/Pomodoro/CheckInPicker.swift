import AppKit
import PomodoroCore

/// The Storm to Sun row on the break lock.
///
/// Buttons take clicks; the key tap still drops every key.
@MainActor
internal final class CheckInPicker: NSObject {
  /// Called with the Check-in, or its skip, to send to the daemon.
  internal var onRequest: (DaemonRequest) -> Void = { _ in
    // Requests before the app sets a handler go nowhere.
  }

  internal func makeRow() -> NSStackView {
    let buttons = Display.checkInChoices.map { choice in
      let button = NSButton(title: choice.title, target: self, action: #selector(pick(_:)))
      button.tag = choice.score
      return button
    }
    let skip = NSButton(title: "Skip", target: self, action: #selector(skip(_:)))
    let row = LockRows.column([LockRows.prompt(Display.checkInPrompt), LockRows.row(buttons + [skip])])
    row.isHidden = true
    return row
  }

  @objc
  private func pick(_ sender: NSButton) {
    onRequest(.checkIn(score: sender.tag))
  }

  @objc
  private func skip(_: NSButton) {
    onRequest(.skipCheckIn)
  }

  deinit {
    // Holds only views that AppKit releases.
  }
}
