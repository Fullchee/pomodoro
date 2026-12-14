import AppKit
import PomodoroCore

/// Jira tickets and Todoist tasks at the right edge of the break lock; a click types one as the intention.
///
/// Only the menu-bar screen shows it, beside the intention field it fills.
@MainActor
internal final class LockPickList {
  private static let inset: CGFloat = 48
  private static let sectionSpacing: CGFloat = 24

  internal var onPick: (String) -> Void = { _ in
    // Picks before the lock sets a handler go nowhere.
  }

  internal let sections: [LockPickSection]
  private let column = LockRows.column([])
  internal var view: NSView { column }

  /// `defaults` remembers which lists are folded.
  internal init(sources: [any PickSource], defaults: UserDefaults) {
    sections = sources.map { LockPickSection(source: $0, defaults: defaults) }
    column.alignment = .leading
    column.spacing = Self.sectionSpacing
    for section in sections {
      section.onPick = { [weak self] intention in self?.onPick(intention) }
      column.addArrangedSubview(section.view)
    }
  }

  /// Called every tick; each list rebuilds only when a line changed.
  internal func refresh() {
    for section in sections {
      section.refresh()
    }
  }

  /// Each break starts from the full lists, so showing them again empties the search fields.
  internal func show(_ visible: Bool) {
    if visible, column.isHidden {
      for section in sections {
        section.clearSearch()
      }
    }
    column.isHidden = !visible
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

  deinit {
    // Holds views that AppKit releases and sources the app owns.
  }
}
