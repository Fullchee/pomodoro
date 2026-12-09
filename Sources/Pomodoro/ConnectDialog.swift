import AppKit
import Foundation
import PomodoroCore

/// The menu's Connect Jira and Connect Todoist items: each dialog asks for a token, then shows whether the list loads.
@MainActor
internal final class ConnectDialog: NSObject {
  private static let fieldWidth: CGFloat = 260
  private static let defaultJiraSite = "https://citylitics.atlassian.net"
  private static let defaultJiraEmail = "fullcheez@citylitics.com"
  private static let jiraTokenPage = "https://id.atlassian.com/manage-profile/security/api-tokens"
  private static let todoistTokenPage = "https://app.todoist.com/app/settings/integrations/developer"

  private let jira: TaskSource<JiraConfig>
  private let todoist: TaskSource<TodoistConfig>

  internal init(jira: TaskSource<JiraConfig>, todoist: TaskSource<TodoistConfig>) {
    self.jira = jira
    self.todoist = todoist
    super.init()
  }

  private static func finish<Config>(_ source: TaskSource<Config>, _ config: Config?) {
    Task {
      let result: String?
      do {
        try config?.validate()
        try await source.connect(config)
        let connected = "Connected: \(source.intentions.count) to pick from"
        result = config == nil ? nil : source.problem?.description ?? connected
      } catch {
        result = "\(error)"
      }
      guard let result else {
        return
      }
      let alert = NSAlert()
      alert.messageText = source.name
      alert.informativeText = result
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
    }
  }

  /// The new config, `.some(nil)` to disconnect, or nil on Cancel.
  private static func askJira(current: JiraConfig?) -> JiraConfig?? {
    let site = field(current?.site.absoluteString ?? defaultJiraSite, placeholder: "Jira site URL (blank disconnects)")
    let email = field(current?.email ?? defaultJiraEmail, placeholder: "Atlassian account email")
    let token = secureField(placeholder: "API token from id.atlassian.com")
    let fields = NSStackView(views: [site, email, token])
    fields.orientation = .vertical
    fields.frame.size = fields.fittingSize
    let alert = NSAlert()
    alert.messageText = "Connect Jira"
    alert.informativeText = "The break lock lists your open tickets. The token stays in your login Keychain."
    alert.accessoryView = fields
    alert.addButton(withTitle: "Connect")
    alert.addButton(withTitle: "Cancel")
    NSApp.activate(ignoringOtherApps: true)
    alert.window.initialFirstResponder = token
    openInBrowser(jiraTokenPage)
    guard alert.runModal() == .alertFirstButtonReturn else {
      return nil
    }
    let siteText = site.stringValue.trimmingCharacters(in: .whitespaces)
    guard !siteText.isEmpty else {
      return .some(nil)
    }
    return JiraConfig(
      site: URL(string: siteText) ?? URL(filePath: siteText),
      email: email.stringValue.trimmingCharacters(in: .whitespaces),
      token: token.stringValue.trimmingCharacters(in: .whitespaces)
    )
  }

  /// The new config, `.some(nil)` to disconnect, or nil on Cancel.
  private static func askTodoist() -> TodoistConfig?? {
    let token = secureField(placeholder: "API token (blank disconnects)")
    token.frame.size = token.fittingSize
    let alert = NSAlert()
    alert.messageText = "Connect Todoist"
    alert.informativeText =
      "The break lock lists tasks due today or overdue. Copy the token from the Todoist page that just opened. "
      + "It stays in your login Keychain."
    alert.accessoryView = token
    alert.addButton(withTitle: "Connect")
    alert.addButton(withTitle: "Cancel")
    NSApp.activate(ignoringOtherApps: true)
    alert.window.initialFirstResponder = token
    openInBrowser(todoistTokenPage)
    guard alert.runModal() == .alertFirstButtonReturn else {
      return nil
    }
    let text = token.stringValue.trimmingCharacters(in: .whitespaces)
    return .some(text.isEmpty ? nil : TodoistConfig(token: text))
  }

  private static func openInBrowser(_ address: String) {
    if let url = URL(string: address) { NSWorkspace.shared.open(url) }
  }

  private static func secureField(placeholder: String) -> NSSecureTextField {
    let field = NSSecureTextField(string: "")
    field.placeholderString = placeholder
    field.widthAnchor.constraint(equalToConstant: fieldWidth).isActive = true
    return field
  }

  private static func field(_ text: String?, placeholder: String) -> NSTextField {
    let field = NSTextField(string: text ?? "")
    field.placeholderString = placeholder
    field.widthAnchor.constraint(equalToConstant: fieldWidth).isActive = true
    return field
  }

  internal func addItems(to menu: NSMenu) {
    let jiraTitle = jira.config.map { "Jira: \($0.email)…" } ?? "Connect Jira…"
    let todoistTitle = todoist.isConnected ? "Todoist: connected…" : "Connect Todoist…"
    for (title, action) in [(jiraTitle, #selector(connectJira)), (todoistTitle, #selector(connectTodoist))] {
      let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
      item.target = self
      menu.addItem(item)
    }
  }

  /// A blank site disconnects.
  @objc
  private func connectJira() {
    if let config = Self.askJira(current: jira.config) { Self.finish(jira, config) }
  }

  /// A blank token disconnects.
  @objc
  private func connectTodoist() {
    if let config = Self.askTodoist() { Self.finish(todoist, config) }
  }

  deinit {
    // Holds sources the app owns.
  }
}
