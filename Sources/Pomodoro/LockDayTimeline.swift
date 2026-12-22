import AppKit
import PomodoroCore

/// Draws the Day timeline under the agenda on the break lock, scrolled to the recent hours.
///
/// Dragging over empty time draws a new section, a click on a section picks it for the editor below, and dragging a
/// section or its edge moves it.
@MainActor
internal final class LockDayTimeline {
  private static let width: CGFloat = 360
  private static let visibleHeight: CGFloat = 260
  private static let backgroundAlpha: CGFloat = 0.05

  internal let view: NSStackView
  private let timeline: DayTimeline
  private let canvas = LockDayCanvas()
  private let scroll = NSScrollView()
  private let editor = LockSectionEditor()
  /// The timeline scrolls to now when a lock shows, then stays where it is put.
  private var scrollPending = true

  internal init(_ timeline: DayTimeline) {
    self.timeline = timeline
    scroll.documentView = canvas
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = true
    scroll.backgroundColor = NSColor.white.withAlphaComponent(Self.backgroundAlpha)
    scroll.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    scroll.heightAnchor.constraint(equalToConstant: Self.visibleHeight).isActive = true
    view = LockRows.column([LockRows.prompt("Today's sessions"), scroll, editor.view])
    view.alignment = .leading
    timeline.onChange = { [weak self] in self?.redraw() }
    canvas.onPointer = { [weak self] phase, top in self?.pointer(phase, at: top) }
    editor.onSave = { [timeline] label, task in timeline.save(label: label, task: task) }
    editor.onDelete = { [timeline] in timeline.delete() }
    editor.onCancel = { [timeline] in timeline.cancel() }
  }

  /// The form fills in on release, so a drag keeps what was typed.
  private func pointer(_ phase: DayTimeline.Pointer, at top: Double) {
    timeline.pointer(phase, at: top)
    if phase == .release, let open = timeline.open {
      editor.show(open)
    }
  }

  private func redraw() {
    if let open = timeline.open {
      editor.update(open)
    } else {
      editor.hide()
    }
    drawCanvas()
  }

  /// Called every tick; redraws only when the layout changed, at most once a minute.
  private func drawCanvas() {
    let selectedID = timeline.open?.section.clientID
    let layout = timeline.layout
    guard layout != canvas.layout || canvas.selectedID != selectedID else {
      return
    }
    canvas.layout = layout
    canvas.selectedID = selectedID
    guard let layout else {
      scrollPending = true
      return
    }
    canvas.frame = NSRect(x: 0, y: 0, width: Self.width, height: LockDayCanvas.height(of: layout))
    canvas.needsDisplay = true
    guard scrollPending else {
      return
    }
    scrollPending = false
    scroll.contentView.scroll(to: NSPoint(x: 0, y: layout.scrollTop(visibleHeight: Double(Self.visibleHeight))))
    scroll.reflectScrolledClipView(scroll.contentView)
  }

  deinit {
    // Holds views that AppKit releases.
  }
}
