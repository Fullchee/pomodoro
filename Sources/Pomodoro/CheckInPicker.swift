import AppKit
import PomodoroCore

/// The Storm to Sun row on the break lock. Buttons take clicks; the key tap still drops every key.
@MainActor
final class CheckInPicker: NSObject {
  /// The score, or nil for Skip.
  var onPick: (Int?) -> Void = { _ in }

  func makeRow() -> NSStackView {
    let prompt = NSTextField(labelWithString: Display.checkInPrompt)
    prompt.font = .systemFont(ofSize: 20, weight: .medium)
    prompt.textColor = .white
    // Selectable text opens Look Up, which activates another app.
    prompt.isSelectable = false
    let buttons = Display.checkInChoices.map { choice in
      let button = NSButton(title: choice.title, target: self, action: #selector(pick(_:)))
      button.tag = choice.score
      return button
    }
    let skip = NSButton(title: "Skip", target: self, action: #selector(skip(_:)))
    let choices = NSStackView(views: buttons + [skip])
    choices.orientation = .horizontal
    choices.spacing = 8
    let row = NSStackView(views: [prompt, choices])
    row.orientation = .vertical
    row.alignment = .centerX
    row.spacing = 12
    row.isHidden = true
    return row
  }

  @objc private func pick(_ sender: NSButton) {
    onPick(sender.tag)
  }

  @objc private func skip(_ sender: NSButton) {
    onPick(nil)
  }
}
