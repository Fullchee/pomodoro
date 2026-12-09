import AppKit
import PomodoroCore

/// Jira tickets and Todoist tasks at the right edge of the break lock; a click types one as the intention.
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

  private let sources: [any PickSource]
  private let column = LockRows.column([])
  private var shown: [[String]] = []
  /// The intention each button types, indexed by the button's tag.
  private var picks: [String] = []
  internal var view: NSView { column }

  internal init(sources: [any PickSource]) {
    self.sources = sources
    super.init()
    column.alignment = .leading
  }

  /// Why a list shows no items, or nil when it shows them.
  internal static func message(for source: any PickSource) -> String? {
    if !source.isConnected {
      return "Connect \(source.name) from the menu bar"
    }
    if let problem = source.problem {
      return problem.description
    }
    return source.intentions.isEmpty ? source.emptyMessage : nil
  }

  /// Rebuilds the lists only when a line changed, since the lock calls this every tick.
  internal func refresh() {
    let lines = sources.map { source in Self.message(for: source).map { [$0] } ?? source.intentions }
    guard lines != shown else {
      return
    }
    shown = lines
    picks = []
    for old in column.arrangedSubviews {
      old.removeFromSuperview()
    }
    for source in sources {
      column.addArrangedSubview(LockRows.prompt(source.name))
      if let message = Self.message(for: source) {
        column.addArrangedSubview(label(message))
        continue
      }
      for intention in source.intentions {
        column.addArrangedSubview(button(intention, tag: picks.count))
        picks.append(intention)
      }
    }
  }

  /// Pins the lists to the right edge of the menu-bar screen's shield.
  internal func attach(to content: NSView) {
    refresh()
    column.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(column)
    NSLayoutConstraint.activate([
      column.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.inset),
      column.centerYAnchor.constraint(equalTo: content.centerYAnchor),
    ])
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
    guard picks.indices.contains(sender.tag) else {
      return
    }
    onPick(picks[sender.tag])
  }

  deinit {
    // Holds views that AppKit releases and sources the app owns.
  }
}
