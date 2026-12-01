import AppKit
import PomodoroCore

private let kLabelFieldWidth: CGFloat = 260

private let kLabelFieldHeight: CGFloat = 24

// swiftlint:disable:next no_magic_numbers
private let kStartChoices = [10, 15, 20, 25, 30, 45]  // the menu's section lengths; the list is the constant

extension AppController {
  internal func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    if let daemonError {
      menu.addItem(disabled(daemonError.description))
    }
    if status?.canStartPlan ?? true { addStartItems(to: menu) }
    switch status?.phase {
    case nil, .idle:
      menu.addItem(item("Set intention for the next session…", #selector(setIntention)))

    case .working, .warning:
      if let section = status?.section, let left = status?.remaining(after: clock.now - polledAt) {
        menu.addItem(disabled("\(section.label): \(Display.clock(left)) left"))
      }
      menu.addItem(item("Change intention…", #selector(setIntention)))
      menu.addItem(item("Done, start break now", #selector(done)))

    case .callHold:
      if let left = status?.remaining(after: clock.now - polledAt) {
        menu.addItem(disabled("In a call: the break starts when it ends, or in \(Display.clock(left))"))
      }
      menu.addItem(item("Change intention…", #selector(setIntention)))
      menu.addItem(item("Done, start break now", #selector(done)))

    case .onBreak:
      menu.addItem(disabled("On break"))
    }
    addExtras(to: menu)
    menu.addItem(.separator())
    for failure in selfTestFailures {
      menu.addItem(disabled("Self-test: \(failure)"))
    }
    menu.addItem(item("Run self-test", #selector(selfTest)))
  }

  private func addExtras(to menu: NSMenu) {
    if let extendTitle {
      menu.addItem(item(extendTitle, #selector(extend)))
    }
    if let penalty = status?.penaltyMinutes, penalty > 0 {
      menu.addItem(disabled("Tamper penalty: next break +\(penalty) min"))
    }
  }

  /// Idle, or an auto-started section a plan may still replace.
  private func addStartItems(to menu: NSMenu) {
    menu.addItem(item("Start \(Rules.defaultSectionMinutes) min", #selector(startDefault)))
    let more = NSMenuItem(title: "Start for", action: nil, keyEquivalent: "")
    let choices = NSMenu()
    for minutes in kStartChoices {
      let choice = item("\(minutes) min", #selector(startMinutes(_:)))
      choice.tag = minutes
      choices.addItem(choice)
    }
    more.submenu = choices
    menu.addItem(more)
    menu.addItem(item("Start with label…", #selector(startWithLabel)))
  }

  private func item(_ title: String, _ action: Selector, target: AnyObject? = nil) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = target ?? self
    return item
  }

  private func disabled(_ title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  @objc
  private func startDefault() {
    start(.single())
  }

  @objc
  private func startMinutes(_ sender: NSMenuItem) {
    start(.single(minutes: sender.tag))
  }

  @objc
  private func startWithLabel() {
    guard let label = askForText("What are you working on?", button: "Start \(Rules.defaultSectionMinutes) min") else {
      return
    }
    start(.single(label: label))
  }

  /// Working, it renames the running section; idle, it labels the next one.
  @objc
  private func setIntention() {
    let label = status?.phase == .idle ? nil : status?.section?.label
    let current = label == Plan.untitled ? "" : label ?? ""
    guard let intention = askForText("What's your intention for this session?", button: "Set", text: current) else {
      return
    }
    send(.setIntention(intention))
  }

  private func start(_ plan: Plan) {
    send(.plan(plan))
  }

  @objc
  private func done() {
    send(.done)
  }

  @objc
  private func selfTest() {
    lock.runSelfTest { failures in
      let alert = NSAlert()
      alert.messageText = failures.isEmpty ? "Self-test passed" : "Self-test failed"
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
  let field = NSTextField(frame: NSRect(x: 0, y: 0, width: kLabelFieldWidth, height: kLabelFieldHeight))
  field.stringValue = text
  alert.accessoryView = field
  alert.addButton(withTitle: button)
  alert.addButton(withTitle: "Cancel")
  NSApp.activate(ignoringOtherApps: true)
  alert.window.initialFirstResponder = field
  return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
}
