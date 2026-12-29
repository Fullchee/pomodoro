import AppKit
import OSLog
import PomodoroCore

/// A rich-text box for what you did today, copied out as your stand-up message.
///
/// The break lock shows it on the menu-bar screen, and `StandupPanel` shows it mid-session.
/// The lock blocks Command, so buttons apply bold and italics.
@MainActor
internal final class StandupNote: NSObject, NSTextViewDelegate {
  internal static var defaultFile: URL {
    URL.applicationSupportDirectory.appending(components: "Pomodoro", "standup.rtf")
  }

  private static let width: CGFloat = 560
  private static let height: CGFloat = 200
  private static let fontSize: CGFloat = 16
  private static let margin: CGFloat = 8
  private static let backgroundAlpha: CGFloat = 0.08
  private static let typingPause: TimeInterval = 10
  private static let clearTitle = "Clear"
  private static let confirmClearTitle = "Clear everything?"

  private static var font: NSFont { .systemFont(ofSize: fontSize) }

  private static var typingAttributes: [NSAttributedString.Key: Any] {
    [.font: font, .foregroundColor: NSColor.white]
  }

  internal let textView = LockTextView(frame: NSRect(x: 0, y: 0, width: width, height: height))
  internal private(set) lazy var view = makeView()

  /// Sends the note's plain text to the Journal.
  internal var request: DaemonRequest { .standupNote(textView.string) }

  /// Whether keys go to the note now.
  internal var isBeingTyped: Bool {
    // The note sits in a window that outlives it, so its unowned window reference is valid.
    let window = unsafe textView.window
    return window?.firstResponder === textView && !textView.isHiddenOrHasHiddenAncestor
  }

  /// When the note last changed; nil once it's put away.
  internal var typedAt: Date?

  /// Focus alone doesn't show typing, since AppKit focuses a text box when a shield opens.
  internal var isMidTyping: Bool {
    isBeingTyped && typedAt.map { Date().timeIntervalSince($0) < Self.typingPause } == true
  }

  private let file: URL
  private let log = Logger(subsystem: "local.pomodoro", category: "standup")
  private let status = NSTextField(labelWithString: "")
  private lazy var clearButton = NSButton(title: Self.clearTitle, target: self, action: #selector(clear(_:)))

  /// `file` keeps the note between breaks and app launches.
  internal init(file: URL) {
    self.file = file
    super.init()
    configureTextView()
    load()
  }

  /// Copies the note for Slack's message box.
  @objc
  internal func copyForSlack(_: Any?) {
    SlackPaste.copy(textView.attributedString())
    status.stringValue = "Copied, ready for the stand-up channel."
  }

  // MARK: Typing

  internal func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    let line = currentLine()
    let parsed = StandupLine(line.text)
    switch selector {
    case #selector(NSResponder.insertNewline(_:)) where parsed.level > 0:
      if let prefix = parsed.nextPrefix {
        textView.insertText("\n" + prefix, replacementRange: textView.selectedRange())
      } else {
        replace(line, with: StandupLine(level: 0, text: ""))
      }
      return true

    case #selector(NSResponder.insertTab(_:)):
      return parsed.indented(by: 1).map { replace(line, with: $0) } != nil

    case #selector(NSResponder.insertBacktab(_:)):
      return parsed.indented(by: -1).map { replace(line, with: $0) } != nil

    default:
      return false
    }
  }

  internal func textDidChange(_: Notification) {
    typedAt = Date()
    disarmClear()
    let line = currentLine()
    if let bullet = StandupLine(line.text).convertingTypedBullet {
      replace(line, with: bullet)
    }
    save()
  }

  /// The paragraph holding the cursor, without its line break.
  private func currentLine() -> (range: NSRange, text: String) {
    let string = textView.string
    guard let cursor = Range(NSRange(location: textView.selectedRange().location, length: 0), in: string) else {
      preconditionFailure("the text view's selection always lies inside its text")
    }
    var line = string.lineRange(for: cursor)
    if string[line].hasSuffix("\n") { line = line.lowerBound..<string.index(before: line.upperBound) }
    return (NSRange(line, in: string), String(string[line]))
  }

  /// Swaps the line's prefix, keeping the formatting of its text; `new.text` is always a suffix of the line.
  private func replace(_ line: (range: NSRange, text: String), with new: StandupLine) {
    let oldPrefix = NSRange(location: line.range.location, length: line.text.utf16.count - new.text.utf16.count)
    let newPrefix = new.stored.dropLast(new.text.count)
    textView.insertText(String(newPrefix), replacementRange: oldPrefix)
  }

  // MARK: Formatting

  @objc
  internal func toggleBold(_: Any?) {
    toggle(.boldFontMask)
  }

  @objc
  private func toggleItalic(_: Any?) {
    toggle(.italicFontMask)
  }

  /// Bullets the cursor's line, or turns a bulleted line back into plain text.
  @objc
  private func toggleBullet(_: Any?) {
    let line = currentLine()
    let parsed = StandupLine(line.text)
    replace(line, with: StandupLine(level: parsed.level == 0 ? 1 : 0, text: parsed.text))
    focus()
  }

  /// Removes the trait when the whole selection has it, and adds it otherwise; an empty selection sets what you type.
  private func toggle(_ trait: NSFontTraitMask) {
    let fonts = NSFontManager.shared
    let selection = textView.selectedRange()
    defer { focus() }
    guard selection.length > 0, let storage = unsafe textView.textStorage else {
      let typing = textView.typingAttributes[.font] as? NSFont ?? Self.font
      let hasTrait = fonts.traits(of: typing).contains(trait)
      textView.typingAttributes[.font] =
        hasTrait ? fonts.convert(typing, toNotHaveTrait: trait) : fonts.convert(typing, toHaveTrait: trait)
      return
    }
    var allHaveTrait = true
    // Neither block touches the stop pointer.
    unsafe storage.enumerateAttribute(.font, in: selection) { value, _, _ in
      if !fonts.traits(of: value as? NSFont ?? Self.font).contains(trait) { allHaveTrait = false }
    }
    guard textView.shouldChangeText(in: selection, replacementString: nil) else {
      return
    }
    storage.beginEditing()
    unsafe storage.enumerateAttribute(.font, in: selection) { value, range, _ in
      let old = value as? NSFont ?? Self.font
      let changed = allHaveTrait ? fonts.convert(old, toNotHaveTrait: trait) : fonts.convert(old, toHaveTrait: trait)
      storage.addAttribute(.font, value: changed, range: range)
    }
    storage.endEditing()
    textView.didChangeText()
  }

  /// The text view sits in a shield window that outlives it, so its unowned window reference is valid.
  internal func focus() {
    unsafe textView.window?.makeFirstResponder(textView)
  }

  // MARK: Clear

  /// The lock can't show a dialog and blocks Undo, so Clear asks for a second click instead.
  @objc
  private func clear(_: Any?) {
    guard clearButton.title == Self.confirmClearTitle else {
      clearButton.title = Self.confirmClearTitle
      return
    }
    textView.string = ""
    textView.typingAttributes = Self.typingAttributes
    save()
    disarmClear()
    status.stringValue = "Cleared"
  }

  private func disarmClear() {
    clearButton.title = Self.clearTitle
    status.stringValue = ""
  }

  // MARK: Storage

  private func load() {
    guard FileManager.default.fileExists(atPath: file.path) else {
      return
    }
    do {
      // A nil documentAttributes pointer is never written through.
      let note = try unsafe NSAttributedString(
        url: file,
        options: [.documentType: NSAttributedString.DocumentType.rtf],
        documentAttributes: nil
      )
      unsafe textView.textStorage?.setAttributedString(note)
    } catch {
      log.error("stand-up note not read: \(error.localizedDescription, privacy: .public)")
      status.stringValue = "Your saved note could not be read: \(error.localizedDescription)"
    }
  }

  private func save() {
    let note = textView.attributedString()
    do {
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      let data = try note.data(
        from: NSRange(location: 0, length: note.length),
        documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
      )
      try data.write(to: file, options: .atomic)
    } catch {
      log.error("stand-up note not saved: \(error.localizedDescription, privacy: .public)")
      status.stringValue = "Not saved: \(error.localizedDescription)"
    }
  }

  // MARK: Views

  private func configureTextView() {
    textView.isRichText = true
    textView.allowsUndo = true
    textView.importsGraphics = false
    textView.isAutomaticQuoteSubstitutionEnabled = false
    textView.isAutomaticDashSubstitutionEnabled = false
    textView.drawsBackground = false
    textView.insertionPointColor = .white
    textView.textContainerInset = NSSize(width: Self.margin, height: Self.margin)
    textView.typingAttributes = Self.typingAttributes
    textView.isVerticallyResizable = true
    textView.isHorizontallyResizable = false
    textView.autoresizingMask = [.width]
    textView.minSize = NSSize(width: 0, height: Self.height)
    textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
    unsafe textView.textContainer?.widthTracksTextView = true
    textView.delegate = self
  }

  private func makeView() -> NSStackView {
    let scroll = NSScrollView()
    scroll.documentView = textView
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = true
    scroll.backgroundColor = NSColor.white.withAlphaComponent(Self.backgroundAlpha)
    scroll.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    scroll.heightAnchor.constraint(equalToConstant: Self.height).isActive = true
    let bold = button("B", #selector(toggleBold(_:)), toolTip: "Bold")
    bold.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
    let italic = button("I", #selector(toggleItalic(_:)), toolTip: "Italic")
    italic.font = NSFontManager.shared.convert(.systemFont(ofSize: NSFont.systemFontSize), toHaveTrait: .italicFontMask)
    let bullet = button("• List", #selector(toggleBullet(_:)), toolTip: "Bullet this line. Typing \"- \" does it too.")
    let copy = button("Copy for Slack", #selector(copyForSlack(_:)), toolTip: "Copy with formatting")
    status.textColor = .white
    status.isSelectable = false
    let column = LockRows.column([
      LockRows.prompt("Stand-up: what did you do today?"),
      LockRows.row([bold, italic, bullet, copy, clearButton]),
      scroll,
      status,
    ])
    column.alignment = .leading
    return column
  }

  private func button(_ title: String, _ action: Selector, toolTip: String) -> NSButton {
    let button = NSButton(title: title, target: self, action: action)
    button.toolTip = toolTip
    return button
  }

  deinit {
    // Holds views that AppKit releases.
  }
}
