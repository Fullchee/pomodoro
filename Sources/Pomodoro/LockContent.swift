import AppKit
import PomodoroCore

/// Everything a lock draws and asks, on whatever views the lock covers the screens with.
///
/// Call `fill` and `show` in any order: every shield always shows the newest screen. When a lock lifts, the Stand-up
/// note goes out through `onRequest`, and the next lock starts with no section open on the Day timeline.
@MainActor
internal final class LockContent {
  private static let lineSpacing: CGFloat = 20

  /// Called with what a click, a typed intention or a lift asks the daemon for.
  internal var onRequest: (DaemonRequest) -> Void = { _ in
    // Requests before the app sets a handler go nowhere.
  }

  /// Called when "Rest" is clicked.
  internal var onRest: () -> Void = {
    // Clicks before the app sets a handler go nowhere.
  }

  private var shown: LockScreen?
  private var lineFields: [[NSTextField]] = []
  private var checkInRows: [NSStackView] = []
  private let picker = CheckInPicker()
  private let prompt = IntentionPrompt()
  private let standup: StandupPanel
  private let standupRow: LockStandupRow
  /// The agenda and Day timeline on the first shield; nil while no shield shows.
  private var dayColumn: NSView?
  private let agenda: LockAgenda
  private let timeline: DayTimeline
  private let day: LockDayTimeline
  private let tickets: LockPickList

  /// "Rest" was clicked on this lock, which puts even an unfinished edit away.
  private var isRestClicked = false

  /// An unfinished edit keeps the agenda and Day timeline up when the review runs out.
  private var hasDayEdit: Bool { !isRestClicked && (timeline.open != nil || agenda.hasNewDraft) }

  /// Where the keyboard is in an unfinished agenda or Day timeline edit.
  private var dayTypingView: NSView? {
    guard hasDayEdit, let dayColumn else {
      return nil
    }
    // The column sits in a shield window that outlives it, so its unowned window reference is valid.
    let focused = unsafe dayColumn.window?.firstResponder as? NSView
    return focused?.isDescendant(of: dayColumn) == true ? focused : nil
  }

  /// The view on the first shield that should take typing: a note or day edit being typed, then the Intention field.
  internal var typingView: NSView? {
    if standup.note.isBeingTyped {
      return standup.note.textView
    }
    return dayTypingView ?? (prompt.isAskingForIntention ? prompt.field : nil)
  }

  /// `defaults` remembers which pick lists are folded.
  internal init(
    standup: StandupPanel,
    calendar: LocalCalendar,
    sources: [any PickSource],
    timeline: DayTimeline,
    defaults: UserDefaults
  ) {
    self.standup = standup
    standupRow = LockStandupRow(note: standup.note)
    agenda = LockAgenda(calendar: calendar)
    self.timeline = timeline
    day = LockDayTimeline(timeline)
    tickets = LockPickList(sources: sources, defaults: defaults)
    tickets.onPick = { [prompt] intention in prompt.choose(intention) }
    picker.onRequest = { [weak self] request in self?.onRequest(request) }
    prompt.onRequest = { [weak self] request in self?.onRequest(request) }
    prompt.onRest = { [weak self] in
      self?.isRestClicked = true
      self?.standupRow.putAway()
      self?.onRest()
    }
  }

  /// Draws on these shields in place of the last ones; an empty list lets the old ones go.
  ///
  /// Only the first shield gets the prompts, so typing has one target.
  internal func fill(_ shields: [NSView]) {
    lineFields = []
    checkInRows = []
    dayColumn = nil
    for shield in shields {
      addRows(to: shield, withPrompts: shield === shields.first)
    }
    drawRows()
  }

  /// Called every tick while a lock shows, and with nil once it lifts.
  internal func show(_ screen: LockScreen?) {
    let lifts = shown != nil && screen == nil
    shown = screen
    drawRows()
    if let screen {
      let now = Date()
      agenda.refresh(now: now)
      timeline.show(upcoming: DayLayout.Upcoming(on: screen, at: now), at: now)
    }
    prompt.show(screen)
    standupRow.show(screen)
    tickets.show(prompt.isAskingForIntention)
    if lifts {
      isRestClicked = false
      agenda.lockLifted()
      timeline.reset()
      onRequest(standup.note.request)
    }
  }

  /// Updates the rows that every shield has its own copy of.
  private func drawRows() {
    let lines = shown?.lines ?? []
    for fields in lineFields {
      for (index, field) in fields.enumerated() {
        field.stringValue = index < lines.count ? lines[index] : ""
      }
    }
    for row in checkInRows {
      row.isHidden = shown?.checkInDue != true
    }
    dayColumn?.isHidden = shown?.showsDay == false && !hasDayEdit
  }

  private func addRows(to shield: NSView, withPrompts: Bool) {
    let fields = ShieldLines.makeFields()
    let checkIn = picker.makeRow()
    lineFields.append(fields)
    checkInRows.append(checkIn)
    let stack = NSStackView(views: fields + [checkIn] + (withPrompts ? takePrompts() : []))
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = Self.lineSpacing
    stack.translatesAutoresizingMaskIntoConstraints = false
    shield.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: shield.centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: shield.centerYAnchor),
    ])
    if withPrompts {
      dayColumn = agenda.attach(to: shield, above: day.view)
      tickets.attach(to: shield)
    }
  }

  /// Only one window can show the Stand-up note's view, so its panel closes first.
  private func takePrompts() -> [NSView] {
    standup.close()
    return [prompt.reviewRow, prompt.intentionRow, prompt.extendRow, standupRow.makeView(), prompt.restButton]
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
