import AppKit
import PomodoroCore

/// Today's Work sessions as a calendar day under the agenda on the break lock, scrolled to the recent hours.
///
/// Dragging over empty time draws a new section, a click on a section picks it for the editor below, and dragging a
/// section or its edge moves it. `DayLayout` and `DayDrag` do the math; this draws and forwards the pointer.
@MainActor
internal final class LockDayTimeline {
  private static let width: CGFloat = 360
  private static let visibleHeight: CGFloat = 260
  private static let pointsPerHour = 72.0
  private static let backgroundAlpha: CGFloat = 0.05

  /// The daemon's merge of the Journal's sections and this Mac's.
  internal var sections: [DaySection] = []
  /// The plan's next section, striped after the break; nil on the start lock or after a plan's last section.
  internal var upcoming: DayLayout.Upcoming?
  /// Sends a new or changed section to the daemon, which answers through `saved(_:)` or `refused(_:)`.
  internal var onSave: ((DaySection) -> Void)?
  internal var onDelete: ((_ clientID: String) -> Void)?
  internal private(set) lazy var view = makeView()
  private let canvas = LockDayCanvas()
  private let scroll = NSScrollView()
  private let editor = LockSectionEditor()
  /// The section in the editor, drawn in place of its saved copy until it is saved or cancelled.
  private var draft: DaySection?
  private var isNew = false
  private var drag: DayDrag?
  private var dragged = false
  private var now = Date()
  /// The timeline scrolls to now when a lock shows, then stays where it is put.
  private var scrollPending = true

  private var shown: [DaySection] {
    guard let draft else {
      return sections
    }
    // Last, so it draws over the others while it moves.
    return sections.filter { $0.clientID != draft.clientID } + [draft]
  }

  /// Called every tick; redraws only when the layout changed, at most once a minute.
  internal func refresh(now: Date) {
    self.now = now
    redraw()
  }

  /// The daemon took the edit: the timeline shows its answer and the editor closes.
  internal func saved(_ today: [DaySection]) {
    sections = today
    close()
  }

  internal func refused(_ message: String) {
    editor.refuse(message)
  }

  /// A new lock starts with nothing picked, scrolled to now.
  internal func reset() {
    close()
    scrollPending = true
  }

  private func close() {
    draft = nil
    drag = nil
    editor.hide()
    redraw()
  }

  private func redraw() {
    let layout = DayLayout(sections: shown, upcoming: upcoming, now: now, pointsPerHour: Self.pointsPerHour)
    guard layout != canvas.layout || canvas.selectedID != draft?.clientID else {
      return
    }
    canvas.layout = layout
    canvas.selectedID = draft?.clientID
    canvas.frame = NSRect(x: 0, y: 0, width: Self.width, height: LockDayCanvas.height(of: layout))
    canvas.needsDisplay = true
    guard scrollPending else {
      return
    }
    scrollPending = false
    scroll.contentView.scroll(to: NSPoint(x: 0, y: layout.scrollTop(visibleHeight: Double(Self.visibleHeight))))
    scroll.reflectScrolledClipView(scroll.contentView)
  }

  private func pointer(_ phase: LockDayCanvas.Pointer, at top: Double) {
    guard let layout = canvas.layout else {
      return
    }
    switch phase {
    case .press:
      drag = DayDrag(at: top, on: layout, sections: shown)
      dragged = false

    case .drag:
      guard let drag else {
        return
      }
      dragged = true
      let section = drag.section(at: top, on: layout)
      draft = section
      editor.showTimes(section)
      redraw()

    case .release:
      guard let drag else {
        return
      }
      self.drag = nil
      released(drag, at: top, on: layout)
    }
  }

  /// A drawn section waits for a label; a moved one saves at once; a click opens the editor.
  private func released(_ drag: DayDrag, at top: Double, on layout: DayLayout) {
    let section = dragged ? drag.section(at: top, on: layout) : drag.grip == .create ? drag.clicked : drag.original
    draft = section
    isNew = drag.grip == .create
    editor.show(section, isNew: isNew)
    redraw()
    if dragged, !isNew {
      onSave?(section)
    }
  }

  private func makeView() -> NSStackView {
    scroll.documentView = canvas
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = true
    scroll.backgroundColor = NSColor.white.withAlphaComponent(Self.backgroundAlpha)
    scroll.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    scroll.heightAnchor.constraint(equalToConstant: Self.visibleHeight).isActive = true
    canvas.onPointer = { [weak self] phase, top in self?.pointer(phase, at: top) }
    editor.onSave = { [weak self] label, task in
      guard let self, var section = draft else {
        return
      }
      section.label = label
      section.task = task
      onSave?(section)
    }
    editor.onDelete = { [weak self] in
      guard let self, let draft, !isNew else {
        return
      }
      onDelete?(draft.clientID)
    }
    editor.onCancel = { [weak self] in self?.close() }
    let column = LockRows.column([LockRows.prompt("Today's sessions"), scroll, editor.view])
    column.alignment = .leading
    return column
  }

  deinit {
    // Holds views that AppKit releases.
  }
}
