import AppKit
import PomodoroCore

/// One service's list on the break lock: a heading that hides or shows it, a search field when the service can search,
/// and one button per intention.
@MainActor
internal final class LockPickSection: NSObject, NSTextFieldDelegate {
  /// What the list shows under its heading.
  internal enum Lines: Equatable {
    case message(String)
    case picks([String])
  }

  private static let width: CGFloat = 360
  private static let headingFontSize: CGFloat = 20
  private static let lineFontSize: CGFloat = 16
  /// Waits for a pause in typing, so each keystroke doesn't send a Jira request.
  private static let searchDelayMilliseconds = 300

  internal var onPick: (String) -> Void = { _ in
    // Picks before the list sets a handler go nowhere.
  }

  internal let view = LockRows.column([])
  internal let searchField: NSTextField?
  private let source: any PickSource
  private let searcher: (any SearchablePickSource)?
  private let defaults: UserDefaults
  private let toggle = NSButton()
  private let items = LockRows.column([])
  private var query = ""
  /// The search answer for `query`, or nil while it is on its way.
  private var found: Result<[String], TaskSourceError>?
  private var searchTask: Task<Void, Never>?
  private var shown: Lines?

  /// Whether the list sits folded under its heading; the lock remembers this across launches.
  internal private(set) var isFolded: Bool {
    get { defaults.bool(forKey: foldedKey) }
    set { defaults.set(newValue, forKey: foldedKey) }
  }

  private var foldedKey: String { "lockFolds\(source.name)" }

  internal init(source: any PickSource, defaults: UserDefaults) {
    self.source = source
    self.defaults = defaults
    searcher = source as? any SearchablePickSource
    searchField = searcher.map { _ in NSTextField() }
    super.init()
    view.alignment = .leading
    items.alignment = .leading
    toggle.isBordered = false
    toggle.target = self
    toggle.action = #selector(fold(_:))
    view.addArrangedSubview(toggle)
    if let searchField {
      searchField.placeholderString = "Search \(source.name)"
      searchField.font = .systemFont(ofSize: Self.lineFontSize)
      searchField.delegate = self
      searchField.target = self
      searchField.action = #selector(pickFirst(_:))
      searchField.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
      view.addArrangedSubview(searchField)
    }
    view.addArrangedSubview(items)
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

  /// A search shows its answer in place of the list; an empty query shows the list.
  internal static func lines(
    for source: any PickSource, query: String, found: Result<[String], TaskSourceError>?
  ) -> Lines {
    guard source.isConnected, !query.isEmpty else {
      return message(for: source).map(Lines.message) ?? .picks(source.intentions)
    }
    switch found {
    case nil:
      return .message("Searching…")

    case .failure(let problem):
      return .message(problem.description)

    case .success(let picks):
      return picks.isEmpty ? .message("No matches") : .picks(picks)
    }
  }

  /// Rebuilds the rows only when a line changed, since the lock calls this every tick.
  internal func refresh() {
    let arrow = isFolded ? "▸" : "▾"
    toggle.attributedTitle = NSAttributedString(
      string: "\(arrow) \(source.name)",
      attributes: [
        .font: NSFont.systemFont(ofSize: Self.headingFontSize, weight: .medium), .foregroundColor: NSColor.white,
      ]
    )
    searchField?.isHidden = isFolded || !source.isConnected
    items.isHidden = isFolded
    let lines = Self.lines(for: source, query: query, found: found)
    guard lines != shown else {
      return
    }
    shown = lines
    for old in items.arrangedSubviews {
      old.removeFromSuperview()
    }
    switch lines {
    case .message(let text):
      items.addArrangedSubview(label(text))

    case .picks(let picks):
      for intention in picks {
        items.addArrangedSubview(button(intention))
      }
    }
  }

  /// Asks the service for intentions matching `text` and shows them, unless a newer search replaced it.
  internal func search(_ text: String) async {
    query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    found = nil
    refresh()
    guard let searcher, !query.isEmpty else {
      return
    }
    let asked = query
    let answer: Result<[String], TaskSourceError>
    do {
      answer = .success(try await searcher.search(asked))
    } catch {
      answer = .failure(error)
    }
    guard asked == query else {
      return
    }
    found = answer
    refresh()
  }

  /// Empties the search field, so each break starts from the full list.
  internal func clearSearch() {
    searchTask?.cancel()
    searchField?.stringValue = ""
    query = ""
    found = nil
    refresh()
  }

  internal func controlTextDidChange(_: Notification) {
    guard let searchField else {
      return
    }
    let text = searchField.stringValue
    searchTask?.cancel()
    searchTask = Task {
      try? await Task.sleep(for: .milliseconds(Self.searchDelayMilliseconds))
      guard !Task.isCancelled else {
        return
      }
      await search(text)
    }
  }

  private func label(_ text: String) -> NSTextField {
    let line = LockRows.prompt(text)
    line.font = .systemFont(ofSize: Self.lineFontSize)
    line.lineBreakMode = .byWordWrapping
    line.preferredMaxLayoutWidth = Self.width
    return line
  }

  private func button(_ title: String) -> NSButton {
    let button = NSButton(title: title, target: self, action: #selector(pick(_:)))
    button.lineBreakMode = .byTruncatingTail
    button.toolTip = title
    button.widthAnchor.constraint(lessThanOrEqualToConstant: Self.width).isActive = true
    return button
  }

  @objc
  private func fold(_: NSButton) {
    isFolded.toggle()
    refresh()
  }

  /// Return in the search field picks the top match.
  @objc
  private func pickFirst(_: NSTextField) {
    if case .picks(let picks) = shown, let first = picks.first { onPick(first) }
  }

  @objc
  private func pick(_ sender: NSButton) {
    onPick(sender.title)
  }

  isolated deinit {
    searchTask?.cancel()
  }
}
