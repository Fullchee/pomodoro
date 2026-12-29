import AppKit
import PomodoroCore

/// The break lock's "Did you do it?" row, the "Rest" and extend buttons and the next session's intention field.
///
/// Only the menu-bar screen shows them, so typing has one target.
@MainActor
internal final class IntentionPrompt: NSObject, NSTextFieldDelegate {
  private static let fieldFontSize: CGFloat = 18
  private static let fieldWidth: CGFloat = 420

  /// Called with what a click or a typed intention asks the daemon for.
  internal var onRequest: (DaemonRequest) -> Void = { _ in
    // Requests before the app sets a handler go nowhere.
  }

  /// Called when "Rest" is clicked.
  internal var onRest: () -> Void = {
    // Clicks before the app sets a handler go nowhere.
  }

  internal let field = IntentionField(width: fieldWidth)
  private let reviewPrompt = LockRows.prompt("")
  internal private(set) lazy var reviewRow = makeReviewRow()
  internal private(set) lazy var intentionRow = makeIntentionRow()
  /// This one only adds time to the break.
  private lazy var extendButton = NSButton(
    title: Display.extendBreakTitle, target: self, action: #selector(extend(_:))
  )
  /// "Add 30 min": ends the break with 30 more minutes of the same section.
  private lazy var extendSectionButton = NSButton(
    title: "", target: self, action: #selector(extendSection(_:))
  )
  /// Both extend buttons side by side.
  internal private(set) lazy var extendRow = LockRows.row([extendButton, extendSectionButton])

  /// Ends the review phase before its time.
  internal private(set) lazy var restButton = NSButton(title: "Rest", target: self, action: #selector(rest(_:)))
  /// The prefill goes in once per lock, so more rest keeps a half-typed Intention.
  private var isPrefilled = false

  internal var isAskingForIntention: Bool { !intentionRow.isHidden }

  /// Return submits; Shift-Return starts a new line, since the lock blocks Option.
  internal static func insertsLineBreak(_ selector: Selector, modifiers: NSEvent.ModifierFlags) -> Bool {
    selector == #selector(NSResponder.insertNewline(_:)) && modifiers.contains(.shift)
  }

  /// Shows the controls `screen` asks for; nil, once the lock lifts, hides them all.
  internal func show(_ screen: LockScreen?) {
    let review = screen?.review
    reviewPrompt.stringValue = review.map(Display.reviewPrompt(label:)) ?? ""
    reviewRow.isHidden = review == nil
    let intentionDue = screen?.intentionDue ?? false
    if intentionDue, !isPrefilled {
      field.prefill = screen?.prefill ?? ""
      field.stringValue = field.prefill
    }
    isPrefilled = screen != nil && (isPrefilled || intentionDue)
    intentionRow.isHidden = !intentionDue
    restButton.isHidden = screen?.phase != .review
    extendButton.isHidden = screen?.extendsBreak != true
    extendSectionButton.title = screen?.extendTitle ?? ""
    extendSectionButton.isHidden = screen?.extendTitle == nil
  }

  /// Types a picked intention, such as a Jira ticket, into the field so Return or Set sends it.
  internal func choose(_ intention: String) {
    field.stringValue = intention
    // The field sits in a shield window that outlives it, so its unowned window reference is valid.
    unsafe field.window?.makeFirstResponder(field)
    field.currentEditor()?.selectedRange = NSRange(location: intention.utf16.count, length: 0)
    field.invalidateIntrinsicContentSize()
  }

  private func makeReviewRow() -> NSStackView {
    let buttons = SectionReview.buttonOrder.enumerated().map { index, review in
      let button = NSButton(title: review.title, target: self, action: #selector(review(_:)))
      button.tag = index
      return button
    }
    return LockRows.column([reviewPrompt, LockRows.row(buttons)])
  }

  private func makeIntentionRow() -> NSStackView {
    field.font = .systemFont(ofSize: Self.fieldFontSize)
    field.placeholderString = "One thing this session is for"
    field.target = self
    field.delegate = self
    field.action = #selector(submit(_:))
    let start = NSButton(title: "Set intention", target: self, action: #selector(submit(_:)))
    let row = LockRows.column([LockRows.prompt(Display.intentionPrompt), LockRows.row([field, start])])
    row.isHidden = true
    return row
  }

  internal func control(_: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    guard Self.insertsLineBreak(selector, modifiers: NSApp.currentEvent?.modifierFlags ?? []) else {
      return false
    }
    textView.insertNewlineIgnoringFieldEditor(nil)
    return true
  }

  @objc
  private func review(_ sender: NSButton) {
    onRequest(.review(SectionReview.buttonOrder[sender.tag]))
  }

  @objc
  private func extend(_: NSButton) {
    onRequest(.extendBreak)
  }

  @objc
  private func extendSection(_: NSButton) {
    onRequest(.extend)
  }

  @objc
  private func rest(_: NSButton) {
    onRest()
  }

  @objc
  private func submit(_: Any) {
    let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      return
    }
    onRequest(.setIntention(text))
  }

  deinit {
    // Holds only views that AppKit releases.
  }
}
