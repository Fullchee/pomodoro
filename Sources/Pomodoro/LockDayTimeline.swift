import AppKit
import PomodoroCore

/// Today's Work sessions as a calendar day under the agenda on the break lock, scrolled to the recent hours.
///
/// Dragging over empty time draws a new section, a click on a section picks it for the editor below, and dragging a
/// section or its edge moves it. `DayEditor` decides the edits; this draws them and talks to the daemon.
@MainActor
internal final class LockDayTimeline {
  private static let width: CGFloat = 360
  private static let visibleHeight: CGFloat = 260
  private static let pointsPerHour = 72.0
  private static let backgroundAlpha: CGFloat = 0.05

  /// The daemon's merge of the Journal's sections and this Mac's.
  internal var sections: [DaySection] {
    get { edits.sections }
    set { edits.sections = newValue }
  }
  /// The plan's next section, striped after the break; nil on the start lock or after a plan's last section.
  internal var upcoming: DayLayout.Upcoming?
  /// Sends a new or changed section to the daemon, which answers through `saved(_:)` or `refused(_:)`.
  internal var onSave: ((DaySection) -> Void)?
  internal var onDelete: ((_ clientID: String) -> Void)?
  internal private(set) lazy var view = makeView()
  private let canvas = LockDayCanvas()
  private let scroll = NSScrollView()
  private let editor = LockSectionEditor()
  private var edits = DayEditor()
  private var now = Date()
  /// The timeline scrolls to now when a lock shows, then stays where it is put.
  private var scrollPending = true

  /// Called every tick; redraws only when the layout changed, at most once a minute.
  internal func refresh(now: Date) {
    self.now = now
    redraw()
  }

  /// The daemon took the edit: the timeline shows its answer and the editor closes.
  internal func saved(_ today: [DaySection]) {
    edits.saved(today)
    editor.hide()
    redraw()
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
    edits.cancel()
    editor.hide()
    redraw()
  }

  private func redraw() {
    let layout = DayLayout(sections: edits.shown, upcoming: upcoming, now: now, pointsPerHour: Self.pointsPerHour)
    guard layout != canvas.layout || canvas.selectedID != edits.selectedID else {
      return
    }
    canvas.layout = layout
    canvas.selectedID = edits.selectedID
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
      edits.press(at: top, on: layout)

    case .drag:
      guard let section = edits.drag(to: top, on: layout) else {
        return
      }
      editor.showTimes(section)
      redraw()

    case .release:
      guard let release = edits.release(at: top, on: layout) else {
        return
      }
      editor.show(release.section, isNew: release.isNew)
      redraw()
      if release.savesNow {
        onSave?(release.section)
      }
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
      guard let self, let section = edits.save(label: label, task: task) else {
        return
      }
      onSave?(section)
    }
    editor.onDelete = { [weak self] in
      guard let self, let clientID = edits.delete() else {
        return
      }
      onDelete?(clientID)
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
