import AppKit
import PomodoroCore

/// The break lock's "Did you do it?" row and the next session's intention field.
///
/// Only the menu-bar screen shows them, so typing has one target.
@MainActor
internal final class IntentionPrompt: NSObject {
  private static let promptFontSize: CGFloat = 20
  private static let fieldFontSize: CGFloat = 18
  private static let fieldWidth: CGFloat = 420
  private static let spacing: CGFloat = 8
  private static let rowSpacing: CGFloat = 12

  internal var onReview: (SectionReview) -> Void = { _ in
    // Answers before the lock sets a handler go nowhere.
  }
  internal var onIntention: (String) -> Void = { _ in
    // Intentions before the lock sets a handler go nowhere.
  }

  internal let field = NSTextField()
  private let reviewPrompt = IntentionPrompt.label("")
  internal private(set) lazy var reviewRow = makeReviewRow()
  internal private(set) lazy var intentionRow = makeIntentionRow()

  internal var isAskingForIntention: Bool { !intentionRow.isHidden }

  private static func label(_ text: String) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: promptFontSize, weight: .medium)
    label.textColor = .white
    // Selectable text opens Look Up, which activates another app.
    label.isSelectable = false
    return label
  }

  private static func column(_ views: [NSView]) -> NSStackView {
    let column = NSStackView(views: views)
    column.orientation = .vertical
    column.alignment = .centerX
    column.spacing = rowSpacing
    return column
  }

  /// `review` is the label to ask about, or nil once answered; `prefill` seeds the field each time it appears.
  internal func show(review: String?, intentionDue: Bool, prefill: String?) {
    reviewPrompt.stringValue = review.map(Display.reviewPrompt(label:)) ?? ""
    reviewRow.isHidden = review == nil
    if intentionDue, intentionRow.isHidden { field.stringValue = prefill ?? "" }
    intentionRow.isHidden = !intentionDue
  }

  private func makeReviewRow() -> NSStackView {
    let buttons = SectionReview.buttonOrder.map { review in
      let button = NSButton(title: review.title, target: self, action: #selector(review(_:)))
      button.identifier = NSUserInterfaceItemIdentifier(review.rawValue)
      return button
    }
    let choices = NSStackView(views: buttons)
    choices.orientation = .horizontal
    choices.spacing = Self.spacing
    return Self.column([reviewPrompt, choices])
  }

  private func makeIntentionRow() -> NSStackView {
    field.font = .systemFont(ofSize: Self.fieldFontSize)
    field.placeholderString = "One thing this session is for"
    field.target = self
    field.action = #selector(submit(_:))
    field.widthAnchor.constraint(equalToConstant: Self.fieldWidth).isActive = true
    let start = NSButton(title: "Set intention", target: self, action: #selector(submit(_:)))
    let entry = NSStackView(views: [field, start])
    entry.orientation = .horizontal
    entry.spacing = Self.spacing
    let row = Self.column([Self.label(Display.intentionPrompt), entry])
    row.isHidden = true
    return row
  }

  @objc
  private func review(_ sender: NSButton) {
    guard let raw = sender.identifier?.rawValue, let review = SectionReview(rawValue: raw) else {
      return
    }
    onReview(review)
  }

  @objc
  private func submit(_: Any) {
    let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      return
    }
    onIntention(text)
  }

  deinit {
    // Holds only views that AppKit releases.
  }
}
