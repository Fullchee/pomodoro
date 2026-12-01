import AppKit

/// The break lock's "Add 30 min" button, one on each screen.
@MainActor
internal final class ExtendButtons: NSObject {
  /// Ends the break with an extension.
  internal var onExtend: () -> Void = {
    // Clicks before the app sets a handler go nowhere.
  }

  private var buttons: [NSButton] = []
  private var title: String?

  /// Shows the button on every screen with this title, or hides it for nil.
  internal func show(_ title: String?) {
    self.title = title
    for button in buttons {
      button.title = title ?? ""
      button.isHidden = title == nil
    }
  }

  internal func makeButton() -> NSButton {
    let button = NSButton(title: title ?? "", target: self, action: #selector(extend(_:)))
    button.isHidden = title == nil
    buttons.append(button)
    return button
  }

  internal func removeAll() {
    buttons = []
  }

  @objc
  private func extend(_: NSButton) {
    onExtend()
  }

  deinit {
    // Holds only buttons that AppKit releases.
  }
}
