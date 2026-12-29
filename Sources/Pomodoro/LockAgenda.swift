import AppKit
import PomodoroCore

/// Today's calendar and a form to add an event, beside the break lock's prompts.
///
/// Only the menu-bar screen shows it, so typing has one target.
@MainActor
internal final class LockAgenda: NSObject {
  private static let width: CGFloat = 360
  private static let lineFontSize: CGFloat = 16
  private static let pastAlpha: CGFloat = 0.45
  private static let inset: CGFloat = 48
  private static let belowSpacing: CGFloat = 24

  private let calendar: LocalCalendar
  private let titleField = NSTextField()
  private let startPicker = NSDatePicker()
  private let lengthPopUp = NSPopUpButton()
  private let status = NSTextField(labelWithString: "")
  private let clock = LockRows.prompt("")
  private let list = LockRows.column([])
  private var shown: [AgendaLine] = []
  /// The title left in the form by an earlier lock.
  private var oldTitle = ""
  private lazy var view = makeView()

  /// The form holds a title typed on this lock and not added yet.
  internal var hasNewDraft: Bool { !titleField.stringValue.isEmpty && titleField.stringValue != oldTitle }

  internal init(calendar: LocalCalendar) {
    self.calendar = calendar
    super.init()
    fill([])
  }

  /// Rebuilds the list only when a line changed, since the lock calls this every tick.
  internal func refresh(now: Date) {
    clock.stringValue = Agenda.clock(now)
    let lines = Agenda.lines(events: calendar.events(at: now), now: now)
    guard lines != shown else {
      return
    }
    shown = lines
    fill(lines)
  }

  private func fill(_ lines: [AgendaLine]) {
    for old in list.arrangedSubviews {
      old.removeFromSuperview()
    }
    guard !lines.isEmpty else {
      list.addArrangedSubview(label("No events today", isPast: true))
      return
    }
    for line in lines {
      let delete = NSButton(title: "✕", target: self, action: #selector(remove(_:)))
      delete.identifier = NSUserInterfaceItemIdentifier(line.id)
      delete.isBordered = false
      delete.contentTintColor = .white
      delete.toolTip = "Delete this event"
      list.addArrangedSubview(LockRows.row([label(line.text, isPast: line.isPast), delete]))
    }
  }

  /// Pins the agenda, with `below` under it, to the left edge of the menu-bar screen's shield and seeds the start time.
  ///
  /// Returns the column that holds both.
  internal func attach(to content: NSView, above below: NSView) -> NSView {
    reset(now: Date())
    let column = LockRows.column([view, below])
    column.alignment = .leading
    column.spacing = Self.belowSpacing
    column.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.inset),
      column.centerYAnchor.constraint(equalTo: content.centerYAnchor),
    ])
    return column
  }

  /// Keeps an unfinished title for the next lock, which doesn't count it as new.
  internal func lockLifted() {
    oldTitle = titleField.stringValue
  }

  private func reset(now: Date) {
    startPicker.dateValue = EventDraft.defaultStart(after: now)
    status.stringValue = ""
  }

  private func label(_ text: String, isPast: Bool) -> NSTextField {
    let line = LockRows.prompt(text)
    line.font = .systemFont(ofSize: Self.lineFontSize)
    line.alphaValue = isPast ? Self.pastAlpha : 1
    line.lineBreakMode = .byTruncatingTail
    line.widthAnchor.constraint(lessThanOrEqualToConstant: Self.width).isActive = true
    return line
  }

  private func makeView() -> NSStackView {
    list.alignment = .leading
    titleField.placeholderString = "New event"
    titleField.target = self
    titleField.action = #selector(add(_:))
    titleField.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    startPicker.datePickerStyle = .textFieldAndStepper
    startPicker.datePickerElements = [.yearMonthDay, .hourMinute]
    startPicker.timeZone = JournalDay.timeZone
    for minutes in EventDraft.minuteChoices {
      lengthPopUp.addItem(withTitle: "\(minutes) min")
      lengthPopUp.lastItem?.tag = minutes
    }
    lengthPopUp.selectItem(withTag: EventDraft.defaultMinutes)
    let addButton = NSButton(title: "Add", target: self, action: #selector(add(_:)))
    status.textColor = .white
    status.isSelectable = false
    let column = LockRows.column([
      LockRows.prompt("Today"), clock, list, titleField, LockRows.row([startPicker, lengthPopUp, addButton]), status,
    ])
    column.alignment = .leading
    return column
  }

  @objc
  private func add(_: Any) {
    let title = titleField.stringValue
    guard let draft = EventDraft(title: title, start: startPicker.dateValue, minutes: lengthPopUp.selectedTag()) else {
      status.stringValue = "The event needs a title"
      return
    }
    do {
      try calendar.add(draft)
      titleField.stringValue = ""
      status.stringValue = "Added \(draft.title)"
      refresh(now: Date())
    } catch {
      status.stringValue = "Not added: \(error.localizedDescription)"
    }
  }

  @objc
  private func remove(_ sender: NSButton) {
    guard let id = sender.identifier?.rawValue, !id.isEmpty else {
      status.stringValue = "Not deleted: the event has no identifier"
      return
    }
    do {
      let now = Date()
      try calendar.remove(id: id, now: now)
      status.stringValue = "Deleted"
      refresh(now: now)
    } catch {
      status.stringValue = "Not deleted: \(error.localizedDescription)"
    }
  }

  deinit {
    // Holds views that AppKit releases and a calendar the app owns.
  }
}
