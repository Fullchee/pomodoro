import AppKit
import PomodoroCore

/// A generic class can't hold a static stored constant.
private let kFieldWidth: CGFloat = 260

/// A Task source's connect item in the menu: it runs the service's form, then shows whether the list loads.
@MainActor
internal final class ConnectDialog<Config: TaskSourceConfig>: NSObject {
  private let source: TaskSource<Config>

  internal init(source: TaskSource<Config>) {
    self.source = source
    super.init()
  }

  private static func alert(for form: ConnectForm, fields: [NSTextField]) -> NSAlert {
    let stack = NSStackView(views: fields)
    stack.orientation = .vertical
    stack.frame.size = stack.fittingSize
    let alert = NSAlert()
    alert.messageText = form.title
    alert.informativeText = form.help
    alert.accessoryView = stack
    alert.addButton(withTitle: "Connect")
    alert.addButton(withTitle: "Cancel")
    alert.window.initialFirstResponder = fields.first { $0 is NSSecureTextField }
    return alert
  }

  private static func textField(for field: ConnectForm.Field) -> NSTextField {
    let box = field.isSecret ? NSSecureTextField(string: field.value) : NSTextField(string: field.value)
    box.placeholderString = field.placeholder
    box.widthAnchor.constraint(equalToConstant: kFieldWidth).isActive = true
    return box
  }

  internal func menuItem() -> NSMenuItem {
    let title = Config.connectForm(current: source.config).menuTitle
    let item = NSMenuItem(title: title, action: #selector(connect), keyEquivalent: "")
    item.target = self
    return item
  }

  @objc
  private func connect() {
    let form = Config.connectForm(current: source.config)
    let fields = form.fields.map { Self.textField(for: $0) }
    let alert = Self.alert(for: form, fields: fields)
    NSApp.activate(ignoringOtherApps: true)
    if let url = URL(string: form.tokenPage) { NSWorkspace.shared.open(url) }
    guard alert.runModal() == .alertFirstButtonReturn else {
      return
    }
    let config = Config.config(typed: fields.map(\.stringValue))
    Task {
      if let config {
        show(await source.connectReport(config).message)
      } else {
        await disconnect()
      }
    }
  }

  /// Shows only a failure.
  private func disconnect() async {
    do {
      try await source.connect(nil)
    } catch {
      show("\(error)")
    }
  }

  private func show(_ message: String) {
    let alert = NSAlert()
    alert.messageText = source.name
    alert.informativeText = message
    NSApp.activate(ignoringOtherApps: true)
    alert.runModal()
  }

  deinit {
    // Holds a source the app owns.
  }
}
