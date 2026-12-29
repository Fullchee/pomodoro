import AppKit
import PomodoroCore

private let kLabelFieldWidth: CGFloat = 260

extension AppController {
  internal func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    if let error = link.error {
      menu.addItem(disabled(error.description))
    }
    for item in link.screen.menuItems {
      menu.addItem(menuItem(for: item))
    }
    menu.addItem(.separator())
    for failure in lock.selfTest.failures {
      menu.addItem(disabled("Lock check: \(failure)"))
    }
    menu.addItem(standup.menuItem())
    let note = standup.note
    menu.addItem(item("Copy stand-up for Slack", #selector(StandupNote.copyForSlack(_:)), target: note))
    menu.addItem(connectJira.menuItem())
    menu.addItem(connectTodoist.menuItem())
    menu.addItem(warningSound.menuItem())
    menu.addItem(item("Check lock", #selector(checkLock)))
  }

  private func menuItem(for shown: MenuItem) -> NSMenuItem {
    switch shown.action {
    case .done:
      return item(shown.title, #selector(done))

    case .extend:
      return item(shown.title, #selector(extend))

    case .setIntention(let seed):
      let asking = item(shown.title, #selector(setIntention(_:)))
      asking.representedObject = seed
      return asking

    case .start:
      return item(shown.title, #selector(start))

    case nil:
      return disabled(shown.title)
    }
  }

  private func item(_ title: String, _ action: Selector, target: AnyObject? = nil) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = target ?? self
    return item
  }

  @objc
  private func start() {
    let asked = askForText("What are you working on?", button: "Start \(Rules.defaultSectionMinutes) min")
    // Every work session needs a label, so a blank answer starts nothing.
    guard let label = asked?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else {
      return
    }
    link.send(.plan(.single(label: label)))
  }

  /// Working, it renames the running section; idle, it labels the next one.
  @objc
  private func setIntention(_ sender: NSMenuItem) {
    let seed = sender.representedObject as? String ?? ""
    guard let intention = askForText("What's your intention for this session?", button: "Set", text: seed) else {
      return
    }
    link.send(.setIntention(intention))
  }

  @objc
  private func extend() {
    link.send(.extend)
  }

  @objc
  private func done() {
    link.send(.done)
  }

  @objc
  private func checkLock() {
    Task {
      let failures = await lock.selfTest.run().value
      let alert = NSAlert()
      alert.messageText = failures.isEmpty ? "Lock check passed" : "Lock check found a problem"
      alert.informativeText = failures.map(\.description).joined(separator: "\n")
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
    }
  }
}

/// The text typed, or nil on Cancel.
@MainActor
private func askForText(_ question: String, button: String, text: String = "") -> String? {
  let alert = NSAlert()
  alert.messageText = question
  let field = IntentionField(width: kLabelFieldWidth)
  field.stringValue = text
  // NSAlert sizes its accessory view from the frame, so the field shows every line it starts with.
  field.frame.size = NSSize(width: kLabelFieldWidth, height: field.intrinsicContentSize.height)
  alert.accessoryView = field
  alert.addButton(withTitle: button)
  alert.addButton(withTitle: "Cancel")
  NSApp.activate(ignoringOtherApps: true)
  alert.window.initialFirstResponder = field
  return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
}

@MainActor
private func disabled(_ title: String) -> NSMenuItem {
  let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
  item.isEnabled = false
  return item
}
