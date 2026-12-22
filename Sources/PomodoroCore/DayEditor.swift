import Foundation

/// The Day timeline's editing: pointer gestures, the draft they make, and what the editor may save or delete.
///
/// The draft draws in place of its saved copy until the daemon answers through `saved(_:)` or the edit is cancelled.
internal struct DayEditor: Equatable, Sendable {
  /// The section a pointer release opens in the editor, and whether it goes to the daemon at once.
  internal struct Release: Equatable, Sendable {
    /// The section the editor shows.
    internal let section: DaySection
    /// A moved or resized section saves on release; a drawn one waits for a label, and a click only opens it.
    internal let savesNow: Bool
  }

  /// The daemon's merge of the Journal's sections and this Mac's.
  internal var sections: [DaySection] = []
  /// The section the editor holds, with its unsaved times.
  internal private(set) var draft: DaySection?
  /// The draft was drawn or clicked in, so it has nothing to delete yet.
  internal private(set) var isNew = false
  private var gesture: DayDrag?
  private var dragged = false

  /// The sections to draw: the saved ones, with the draft last so it draws over the others while it moves.
  internal var shown: [DaySection] {
    guard let draft else {
      return sections
    }
    return sections.filter { $0.clientID != draft.clientID } + [draft]
  }

  /// Starts a gesture at `top`: on a section's edge or middle, or on empty time.
  internal mutating func press(at top: Double, on layout: DayLayout) {
    gesture = DayDrag(at: top, on: layout, sections: shown)
    dragged = false
  }

  /// Moves the draft with the pointer; does nothing with no gesture under way.
  internal mutating func drag(to top: Double, on layout: DayLayout) {
    guard let gesture else {
      return
    }
    dragged = true
    draft = gesture.section(at: top, on: layout)
    isNew = gesture.grip == .create
  }

  /// Ends the gesture and opens its section in the editor; nil with no gesture under way.
  internal mutating func release(at top: Double, on layout: DayLayout) -> Release? {
    guard let gesture else {
      return nil
    }
    self.gesture = nil
    isNew = gesture.grip == .create
    let section: DaySection
    if dragged {
      section = gesture.section(at: top, on: layout)
    } else {
      section = isNew ? gesture.clicked : gesture.original
    }
    draft = section
    return Release(section: section, savesNow: dragged && !isNew)
  }

  /// The draft with the typed label and task, for the daemon; nil with nothing open.
  internal func save(label: String, task: String) -> DaySection? {
    guard var section = draft else {
      return nil
    }
    section.label = label
    section.task = task
    return section
  }

  /// The open section's ID, for the daemon to delete; nil with nothing open or a new section.
  internal func delete() -> String? {
    guard let draft, !isNew else {
      return nil
    }
    return draft.clientID
  }

  /// Drops the draft and any gesture, so the saved sections show.
  internal mutating func cancel() {
    draft = nil
    gesture = nil
  }

  /// The daemon took the edit: its answer replaces the sections and the editor closes.
  internal mutating func saved(_ today: [DaySection]) {
    sections = today
    cancel()
  }
}
