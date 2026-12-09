import AppKit
import Foundation
import PomodoroCore

/// The menu's Connect Jira dialog: asks for the site, email and API token, then shows whether the tickets load.
@MainActor
internal enum JiraConnectDialog {
  private static let fieldWidth: CGFloat = 260

  /// A blank site disconnects.
  internal static func run(_ jira: JiraTickets) {
    guard let config = ask(current: jira.config) else {
      return
    }
    Task {
      let result: String?
      do {
        try config?.validate()
        try await jira.connect(config)
        result = config == nil ? nil : jira.problem?.description ?? "Connected: \(jira.tickets.count) open tickets"
      } catch {
        result = "\(error)"
      }
      guard let result else {
        return
      }
      let alert = NSAlert()
      alert.messageText = "Jira"
      alert.informativeText = result
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
    }
  }

  /// The new config, `.some(nil)` to disconnect, or nil on Cancel.
  private static func ask(current: JiraConfig?) -> JiraConfig?? {
    let site = field(current?.site.absoluteString, placeholder: "https://example.atlassian.net (blank disconnects)")
    let email = field(current?.email, placeholder: "Atlassian account email")
    let token = NSSecureTextField(string: "")
    token.placeholderString = "API token from id.atlassian.com"
    token.widthAnchor.constraint(equalToConstant: fieldWidth).isActive = true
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
    alert.window.initialFirstResponder = current == nil ? site : token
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

  private static func field(_ text: String?, placeholder: String) -> NSTextField {
    let field = NSTextField(string: text ?? "")
    field.placeholderString = placeholder
    field.widthAnchor.constraint(equalToConstant: fieldWidth).isActive = true
    return field
  }
}
