import AppKit

/// One service's list on the break lock: a heading that hides or shows it, a search field while the service can search,
/// and one button per intention.
@MainActor
internal final class LockPickSection: NSObject, NSTextFieldDelegate {
  private static let width: CGFloat = 360
  private static let headingFontSize: CGFloat = 20
  private static let lineFontSize: CGFloat = 16

  internal var onPick: (String) -> Void = { _ in
    // Picks before the list sets a handler go nowhere.
  }

  internal let view = LockRows.column([])
  internal let searchField = NSTextField()
  private let source: any PickSource
  private let defaults: UserDefaults
  private let toggle = NSButton()
  private let items = LockRows.column([])
  private var shown: PickLines?

  /// Whether the list sits folded under its heading; the lock remembers this across launches.
  internal private(set) var isFolded: Bool {
    get { defaults.bool(forKey: foldedKey) }
    set { defaults.set(newValue, forKey: foldedKey) }
  }

  private var foldedKey: String { "lockFolds\(source.name)" }

  internal init(source: any PickSource, defaults: UserDefaults) {
    self.source = source
    self.defaults = defaults
    super.init()
    view.alignment = .leading
    items.alignment = .leading
    toggle.isBordered = false
    toggle.target = self
    toggle.action = #selector(fold(_:))
    view.addArrangedSubview(toggle)
    searchField.placeholderString = "Search \(source.name)"
    searchField.font = .systemFont(ofSize: Self.lineFontSize)
    searchField.delegate = self
    searchField.target = self
    searchField.action = #selector(pickTopMatch(_:))
    searchField.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    view.addArrangedSubview(searchField)
    view.addArrangedSubview(items)
    source.onChange = { [weak self] in self?.draw() }
    draw()
  }

  /// Rebuilds the rows only when a line changed, so a re-read of the same list keeps its buttons.
  private func draw() {
    let arrow = isFolded ? "▸" : "▾"
    toggle.attributedTitle = NSAttributedString(
      string: "\(arrow) \(source.name)",
      attributes: [
        .font: NSFont.systemFont(ofSize: Self.headingFontSize, weight: .medium), .foregroundColor: NSColor.white,
      ]
    )
    searchField.isHidden = isFolded || !source.canSearch
    items.isHidden = isFolded
    let lines = source.lines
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

  /// Empties the search field, so each break starts from the full list.
  internal func clearSearch() {
    searchField.stringValue = ""
    source.search("")
  }

  internal func controlTextDidChange(_: Notification) {
    source.search(searchField.stringValue)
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
    draw()
  }

  @objc
  private func pickTopMatch(_: NSTextField) {
    if let match = source.lines.topMatch { onPick(match) }
  }

  @objc
  private func pick(_ sender: NSButton) {
    onPick(sender.title)
  }

  deinit {
    // Holds views that AppKit releases and a source the app owns.
  }
}
