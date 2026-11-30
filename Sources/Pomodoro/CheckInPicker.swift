import AppKit
import PomodoroCore

/// The Storm to Sun row on the break lock.
///
/// Buttons take clicks; the key tap still drops every key.
@MainActor
internal final class CheckInPicker: NSObject {
  private static let promptFontSize: CGFloat = 20
  private static let choiceSpacing: CGFloat = 8
  private static let rowSpacing: CGFloat = 12

  /// The score, or nil for Skip.
  internal var onPick: (Int?) -> Void = { _ in
    // Picks before the lock sets a handler go nowhere.
  }

  internal func makeRow() -> NSStackView {
    let prompt = NSTextField(labelWithString: Display.checkInPrompt)
    prompt.font = .systemFont(ofSize: Self.promptFontSize, weight: .medium)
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
    choices.spacing = Self.choiceSpacing
    let row = NSStackView(views: [prompt, choices])
    row.orientation = .vertical
    row.alignment = .centerX
    row.spacing = Self.rowSpacing
    row.isHidden = true
    return row
  }

  @objc
  private func pick(_ sender: NSButton) {
    onPick(sender.tag)
  }

  @objc
  private func skip(_: NSButton) {
    onPick(nil)
  }

  deinit {
    // Holds only views that AppKit releases.
  }
}
