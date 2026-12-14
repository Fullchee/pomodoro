import AppKit
import PomodoroCore

/// Today's Work sessions as a calendar day under the agenda on the break lock, scrolled to the recent hours.
///
/// `DayLayout` places everything; this only draws it.
@MainActor
internal final class LockDayTimeline {
  /// Draws one `DayLayout` in a flipped view, so y grows downward like the layout's tops.
  private final class Canvas: NSView {
    private static let padding: CGFloat = 8
    private static let hourColumn: CGFloat = 64
    private static let blockLeft: CGFloat = 70
    private static let rightGap: CGFloat = 4
    private static let corner: CGFloat = 6
    private static let textInset: CGFloat = 4
    private static let lineHeight: CGFloat = 14
    private static let lengthWidth: CGFloat = 44
    private static let smallFont: CGFloat = 10
    private static let labelFont: CGFloat = 12
    private static let gridAlpha: CGFloat = 0.12
    private static let hourAlpha: CGFloat = 0.55
    private static let missedAlpha: CGFloat = 0.12
    private static let upcomingAlpha: CGFloat = 0.2
    private static let stripeAlpha: CGFloat = 0.45
    private static let stripeGap: CGFloat = 8
    private static let dashLength: CGFloat = 4
    private static let dashGap: CGFloat = 3
    private static let dash = [dashLength, dashGap]
    private static let allLines = 3
    private static let nowLineWidth: CGFloat = 1.5
    private static let pillWidth: CGFloat = 60
    private static let pillHeight: CGFloat = 16
    private static let dimText: CGFloat = 0.7
    private static let half: CGFloat = 2

    var layout: DayLayout?

    override var isFlipped: Bool { true }

    static func height(of layout: DayLayout) -> CGFloat {
      CGFloat(layout.height) + padding * half
    }

    override func draw(_: NSRect) {
      guard let layout else {
        return
      }
      for hour in layout.hours {
        drawHour(hour)
      }
      for block in layout.blocks {
        drawBlock(block)
      }
      drawNow(layout)
    }

    private func y(_ top: Double) -> CGFloat {
      CGFloat(top) + Self.padding
    }

    private func drawHour(_ hour: DayLayout.Hour) {
      let line = NSBezierPath()
      line.move(to: NSPoint(x: Self.hourColumn, y: y(hour.top)))
      line.line(to: NSPoint(x: bounds.width, y: y(hour.top)))
      NSColor.white.withAlphaComponent(Self.gridAlpha).setStroke()
      line.stroke()
      let text = attributed(hour.text, size: Self.smallFont, color: .white.withAlphaComponent(Self.hourAlpha))
      text.draw(at: NSPoint(x: 0, y: y(hour.top) - Self.lineHeight / Self.half))
    }

    private func drawBlock(_ block: DayLayout.Block) {
      let rect = NSRect(
        x: Self.blockLeft,
        y: y(block.top),
        width: bounds.width - Self.blockLeft - Self.rightGap,
        height: CGFloat(block.height)
      )
      let shape = NSBezierPath(roundedRect: rect, xRadius: Self.corner, yRadius: Self.corner)
      let red = NSColor.systemRed
      var textColor = NSColor.white
      switch block.kind {
      case .done:
        red.setFill()
        shape.fill()

      case .missed:
        red.withAlphaComponent(Self.missedAlpha).setFill()
        shape.fill()
        // The array outlives the call, which copies the pattern.
        unsafe shape.setLineDash(Self.dash, count: Self.dash.count, phase: 0)
        red.setStroke()
        shape.stroke()
        textColor = .white.withAlphaComponent(Self.dimText)

      case .upcoming:
        red.withAlphaComponent(Self.upcomingAlpha).setFill()
        shape.fill()
        drawStripes(in: rect, clippedTo: shape)
        red.setStroke()
        shape.stroke()
      }
      drawText(block, in: rect, color: textColor)
    }

    private func drawStripes(in rect: NSRect, clippedTo shape: NSBezierPath) {
      NSGraphicsContext.saveGraphicsState()
      shape.addClip()
      let stripes = NSBezierPath()
      var stripeX = rect.minX - rect.height
      while stripeX < rect.maxX {
        stripes.move(to: NSPoint(x: stripeX, y: rect.maxY))
        stripes.line(to: NSPoint(x: stripeX + rect.height, y: rect.minY))
        stripeX += Self.stripeGap
      }
      NSColor.systemRed.withAlphaComponent(Self.stripeAlpha).setStroke()
      stripes.stroke()
      NSGraphicsContext.restoreGraphicsState()
    }

    /// The label always shows; the start time and task follow when the block is tall enough.
    private func drawText(_ block: DayLayout.Block, in rect: NSRect, color: NSColor) {
      let fits = Int((rect.height - Self.textInset) / Self.lineHeight)
      let start = attributed(block.start, size: Self.smallFont, color: color)
      let label = attributed(block.label, size: Self.labelFont, color: color, bold: true)
      let task = attributed(block.task, size: Self.smallFont, color: color.withAlphaComponent(Self.dimText))
      let lines = fits >= Self.allLines ? [start, label, task] : fits > 1 ? [start, label] : [label]
      let textWidth = rect.width - Self.textInset * Self.half
      for (row, line) in lines.enumerated() {
        let isLast = row == lines.count - 1
        let lineRect = NSRect(
          x: rect.minX + Self.textInset,
          y: rect.minY + Self.textInset / Self.half + CGFloat(row) * Self.lineHeight,
          width: isLast ? textWidth - Self.lengthWidth : textWidth,
          height: Self.lineHeight
        )
        line.draw(with: lineRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
      }
      let length = attributed(block.length, size: Self.smallFont, color: color, alignment: .right)
      let lengthTop = max(rect.maxY - Self.lineHeight - Self.textInset / Self.half, rect.minY)
      length.draw(
        with: NSRect(
          x: rect.maxX - Self.lengthWidth - Self.textInset,
          y: lengthTop,
          width: Self.lengthWidth,
          height: Self.lineHeight
        ),
        options: [.usesLineFragmentOrigin]
      )
    }

    private func drawNow(_ layout: DayLayout) {
      let top = y(layout.nowTop)
      let line = NSBezierPath()
      line.lineWidth = Self.nowLineWidth
      line.move(to: NSPoint(x: Self.pillWidth, y: top))
      line.line(to: NSPoint(x: bounds.width, y: top))
      NSColor.systemRed.setStroke()
      line.stroke()
      let pill = NSRect(x: 0, y: top - Self.pillHeight / Self.half, width: Self.pillWidth, height: Self.pillHeight)
      NSColor.systemRed.setFill()
      NSBezierPath(roundedRect: pill, xRadius: Self.pillHeight / Self.half, yRadius: Self.pillHeight / Self.half).fill()
      let text = attributed(layout.nowText, size: Self.smallFont, color: .white, bold: true, alignment: .center)
      let textHeight = text.size().height
      text.draw(
        with: NSRect(x: 0, y: top - textHeight / Self.half, width: Self.pillWidth, height: textHeight),
        options: [.usesLineFragmentOrigin]
      )
    }

    private func attributed(
      _ text: String,
      size: CGFloat,
      color: NSColor,
      bold: Bool = false,
      alignment: NSTextAlignment = .left
    ) -> NSAttributedString {
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineBreakMode = .byTruncatingTail
      paragraph.alignment = alignment
      return NSAttributedString(
        string: text,
        attributes: [
          .font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size),
          .foregroundColor: color,
          .paragraphStyle: paragraph,
        ]
      )
    }

    deinit {
      // Holds only the layout it draws.
    }
  }

  private static let width: CGFloat = 360
  private static let visibleHeight: CGFloat = 260
  private static let pointsPerHour = 72.0
  private static let backgroundAlpha: CGFloat = 0.05

  /// The daemon's merge of the Journal's sections and this Mac's.
  internal var sections: [DaySection] = []
  /// The plan's next section, striped after the break; nil on the start lock or after a plan's last section.
  internal var upcoming: DayLayout.Upcoming?
  internal private(set) lazy var view = makeView()
  private let canvas = Canvas()
  private let scroll = NSScrollView()

  /// Called every tick; redraws only when the layout changed, at most once a minute.
  internal func refresh(now: Date) {
    let layout = DayLayout(sections: sections, upcoming: upcoming, now: now, pointsPerHour: Self.pointsPerHour)
    guard layout != canvas.layout else {
      return
    }
    canvas.layout = layout
    canvas.frame = NSRect(x: 0, y: 0, width: Self.width, height: Canvas.height(of: layout))
    canvas.needsDisplay = true
    scroll.contentView.scroll(to: NSPoint(x: 0, y: layout.scrollTop(visibleHeight: Double(Self.visibleHeight))))
    scroll.reflectScrolledClipView(scroll.contentView)
  }

  private func makeView() -> NSStackView {
    scroll.documentView = canvas
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = true
    scroll.backgroundColor = NSColor.white.withAlphaComponent(Self.backgroundAlpha)
    scroll.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
    scroll.heightAnchor.constraint(equalToConstant: Self.visibleHeight).isActive = true
    let column = LockRows.column([LockRows.prompt("Today's sessions"), scroll])
    column.alignment = .leading
    return column
  }

  deinit {
    // Holds views that AppKit releases.
  }
}
