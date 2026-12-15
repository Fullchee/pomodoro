import Foundation

/// The Day timeline's editing: pointer gestures, the draft they make, and what the editor may save or delete.
///
/// The draft draws in place of its saved copy until the daemon answers through `saved(_:)` or the edit is cancelled.
public struct DayEditor: Equatable, Sendable {
  /// What a pointer release on the Day timeline opens in the editor, and whether it goes to the daemon at once.
  public struct Release: Equatable, Sendable {
    /// The section the editor shows.
    public let section: DaySection
    /// A drawn or clicked-in section: it has nothing to delete yet.
    public let isNew: Bool
    /// A moved or resized section saves on release; a drawn one waits for a label, and a click only opens it.
    public let savesNow: Bool
  }

  /// The daemon's merge of the Journal's sections and this Mac's.
  public var sections: [DaySection]
  private var draft: DaySection?
  private var isNew = false
  private var gesture: DayDrag?
  private var dragged = false

  /// The section the editor holds, outlined on the timeline.
  public var selectedID: String? {
    draft?.clientID
  }

  /// The sections to draw: the saved ones, with the draft last so it draws over the others while it moves.
  public var shown: [DaySection] {
    guard let draft else {
      return sections
    }
    return sections.filter { $0.clientID != draft.clientID } + [draft]
  }

  /// Starts with `sections` saved and nothing open.
  public init(sections: [DaySection] = []) {
    self.sections = sections
  }

  /// Starts a gesture at `top`: on a section's edge or middle, or on empty time.
  public mutating func press(at top: Double, on layout: DayLayout) {
    gesture = DayDrag(at: top, on: layout, sections: shown)
    dragged = false
  }

  /// Follows the pointer; returns the draft whose times the editor shows, or nil with no gesture under way.
  @discardableResult
  public mutating func drag(to top: Double, on layout: DayLayout) -> DaySection? {
    guard let gesture else {
      return nil
    }
    dragged = true
    let section = gesture.section(at: top, on: layout)
    draft = section
    return section
  }

  /// Ends the gesture and opens its section in the editor; nil with no gesture under way.
  public mutating func release(at top: Double, on layout: DayLayout) -> Release? {
    guard let gesture else {
      return nil
    }
    self.gesture = nil
    let isCreate = gesture.grip == .create
    let section: DaySection
    if dragged {
      section = gesture.section(at: top, on: layout)
    } else {
      section = isCreate ? gesture.clicked : gesture.original
    }
    draft = section
    isNew = isCreate
    return Release(section: section, isNew: isNew, savesNow: dragged && !isNew)
  }

  /// The draft with the typed label and task, for the daemon; nil with nothing open.
  public func save(label: String, task: String) -> DaySection? {
    guard var section = draft else {
      return nil
    }
    section.label = label
    section.task = task
    return section
  }

  /// The open section's ID, for the daemon to delete; nil with nothing open or a new section.
  public func delete() -> String? {
    guard let draft, !isNew else {
      return nil
    }
    return draft.clientID
  }

  /// Drops the draft and any gesture, so the saved sections show.
  public mutating func cancel() {
    draft = nil
    gesture = nil
  }

  /// The daemon took the edit: its answer replaces the sections and the editor closes.
  public mutating func saved(_ today: [DaySection]) {
    sections = today
    cancel()
  }
}
