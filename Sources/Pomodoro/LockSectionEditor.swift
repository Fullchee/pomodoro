import AppKit
import PomodoroCore

/// The form under the Day timeline for the section picked or drawn there: its label, task and times.
@MainActor
internal final class LockSectionEditor: NSObject {
  private static let labelWidth: CGFloat = 200
  private static let taskWidth: CGFloat = 152

  /// Saves with the typed label and task.
  internal var onSave: ((_ label: String, _ task: String) -> Void)?
  internal var onDelete: (() -> Void)?
  internal var onCancel: (() -> Void)?
  internal private(set) lazy var view = makeView()

  private let labelField = NSTextField()
  private let taskField = NSTextField()
  private let times = NSTextField(labelWithString: "")
  private let status = NSTextField(labelWithString: "")
  private lazy var deleteButton = NSButton(title: "Delete", target: self, action: #selector(delete(_:)))

  /// Shows `section`; a new one has nothing to delete yet.
  internal func show(_ section: DaySection, isNew: Bool) {
    labelField.stringValue = section.label
    taskField.stringValue = section.task
    showTimes(section)
    deleteButton.isHidden = isNew
    status.stringValue = ""
    view.isHidden = false
    // The field sits in a shield window that outlives it, so its unowned window reference is valid.
    unsafe view.window?.makeFirstResponder(labelField)
  }

  /// Follows a drag, keeping what was typed.
  internal func showTimes(_ section: DaySection) {
    times.stringValue = "\(Agenda.clock(section.startedAt)) – \(Agenda.clock(section.endedAt))"
  }

  internal func hide() {
    view.isHidden = true
  }

  internal func refuse(_ message: String) {
    status.stringValue = message
  }

  private func makeView() -> NSStackView {
    labelField.placeholderString = "Label"
    labelField.target = self
    labelField.action = #selector(save(_:))
    labelField.widthAnchor.constraint(equalToConstant: Self.labelWidth).isActive = true
    taskField.placeholderString = "Task (optional)"
    taskField.target = self
    taskField.action = #selector(save(_:))
    taskField.widthAnchor.constraint(equalToConstant: Self.taskWidth).isActive = true
    for text in [times, status] {
      text.textColor = .white
      // Selectable text opens Look Up, which activates another app.
      text.isSelectable = false
    }
    let save = NSButton(title: "Save", target: self, action: #selector(save(_:)))
    let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancel(_:)))
    let column = LockRows.column([
      LockRows.row([labelField, taskField]), LockRows.row([times, save, deleteButton, cancel]), status,
    ])
    column.alignment = .leading
    column.isHidden = true
    return column
  }

  @objc
  private func save(_: Any) {
    onSave?(labelField.stringValue, taskField.stringValue)
  }

  @objc
  private func delete(_: Any) {
    onDelete?()
  }

  @objc
  private func cancel(_: Any) {
    onCancel?()
  }

  deinit {
    // Holds views that AppKit releases.
  }
}
