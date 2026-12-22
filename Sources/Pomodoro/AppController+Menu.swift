import AppKit
import OSLog
import PomodoroCore

private let kLabelFieldWidth: CGFloat = 260

extension AppController {
  internal func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    if let error = daemonView.error {
      menu.addItem(disabled(error.description))
    }
    for item in daemonView.screen(at: clock.now).menuItems {
      menu.addItem(menuItem(for: item))
    }
    menu.addItem(.separator())
    for failure in selfTestFailures {
      menu.addItem(disabled("Lock check: \(failure)"))
    }
    menu.addItem(lock.standup.menuItem())
    let note = lock.standup.note
    menu.addItem(item("Copy stand-up for Slack", #selector(StandupNote.copyForSlack(_:)), target: note))
    connect.addItems(to: menu)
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
    send(.plan(.single(label: label)))
  }

  /// Working, it renames the running section; idle, it labels the next one.
  @objc
  private func setIntention(_ sender: NSMenuItem) {
    let seed = sender.representedObject as? String ?? ""
    guard let intention = askForText("What's your intention for this session?", button: "Set", text: seed) else {
      return
    }
    send(.setIntention(intention))
  }

  /// On the break lock a refusal alert would sit unseen behind the shield, so there it only logs.
  @objc
  internal func extend() {
    guard daemonView.beginExtension() else {
      return
    }
    render()
    Task {
      let response = await daemon.send(.extend)
      daemonView.endExtension(response, at: clock.now)
      // Before the alert, so a lock that just ended doesn't cover it.
      render()
      if case .failure(let error) = response {
        if enforcesBreak {
          log.error("extend refused on the lock: \(error.description, privacy: .public)")
        } else {
          showRefusal(error)
        }
      }
    }
  }

  @objc
  private func done() {
    send(.done)
  }

  @objc
  private func checkLock() {
    lock.runSelfTest { failures in
      let alert = NSAlert()
      alert.messageText = failures.isEmpty ? "Lock check passed" : "Lock check failed"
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
