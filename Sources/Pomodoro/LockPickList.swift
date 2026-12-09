import AppKit
import PomodoroCore

/// Your open Jira tickets at the right edge of the break lock; a click types one as the intention.
///
/// Only the menu-bar screen shows it, beside the intention field it fills.
@MainActor
internal final class LockPickList: NSObject {
  private static let width: CGFloat = 360
  private static let lineFontSize: CGFloat = 16
  private static let inset: CGFloat = 48

  internal var onPick: (String) -> Void = { _ in
    // Picks before the lock sets a handler go nowhere.
  }

  private let source: TaskSource
  private let list = LockRows.column([])
  private var shown: [String] = []
  internal private(set) lazy var view = makeView()

  internal init(source: TaskSource) {
    self.source = source
    super.init()
  }

  /// Why the panel lists no tickets, or nil when it lists them.
  internal static func message(config: JiraConfig?, tickets: [JiraTicket], problem: TaskSourceError?) -> String? {
    if config == nil {
      return "Connect Jira from the menu bar"
    }
    if let problem {
      return problem.description
    }
    return tickets.isEmpty ? "No open tickets" : nil
  }

  /// Rebuilds the list only when a line changed, since the lock calls this every tick.
  internal func refresh() {
    let message = Self.message(config: source.config, tickets: source.tickets, problem: source.problem)
    let lines = message.map { [$0] } ?? source.tickets.map(\.intention)
    guard lines != shown else {
      return
    }
    shown = lines
    for old in list.arrangedSubviews {
      old.removeFromSuperview()
    }
    if let message {
      list.addArrangedSubview(label(message))
      return
    }
    for (index, ticket) in source.tickets.enumerated() {
      list.addArrangedSubview(button(ticket.intention, tag: index))
    }
  }

  /// Pins the panel to the right edge of the menu-bar screen's shield.
  internal func attach(to content: NSView) {
    refresh()
    view.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(view)
    NSLayoutConstraint.activate([
      view.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.inset),
      view.centerYAnchor.constraint(equalTo: content.centerYAnchor),
    ])
  }

  private func makeView() -> NSStackView {
    list.alignment = .leading
    let column = LockRows.column([LockRows.prompt("Jira"), list])
    column.alignment = .leading
    return column
  }

  private func label(_ text: String) -> NSTextField {
    let line = LockRows.prompt(text)
    line.font = .systemFont(ofSize: Self.lineFontSize)
    line.lineBreakMode = .byWordWrapping
    line.preferredMaxLayoutWidth = Self.width
    return line
  }

  private func button(_ title: String, tag: Int) -> NSButton {
    let button = NSButton(title: title, target: self, action: #selector(pick(_:)))
    button.tag = tag
    button.lineBreakMode = .byTruncatingTail
    button.toolTip = title
    button.widthAnchor.constraint(lessThanOrEqualToConstant: Self.width).isActive = true
    return button
  }

  @objc
  private func pick(_ sender: NSButton) {
    guard source.tickets.indices.contains(sender.tag) else {
      return
    }
    onPick(source.tickets[sender.tag].intention)
  }

  deinit {
    // Holds views that AppKit releases and a ticket source the app owns.
  }
}
