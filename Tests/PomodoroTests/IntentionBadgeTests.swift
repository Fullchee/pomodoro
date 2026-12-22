import AppKit
import Testing

@testable import Pomodoro

@MainActor
@Suite(.showsWindows)
internal struct IntentionBadgeTests {
  private static func mouse(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type,
        location: point,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: window.windowNumber,
        context: nil,
        eventNumber: 0,
        clickCount: 1,
        pressure: 1
      )
    )
  }

  @Test(arguments: ["Draft", "15m · DEV-123 Write the spec for the new badge"])
  internal func aLabelThatFitsShowsInFull(label: String) throws {
    let badge = IntentionBadge()
    badge.show(label, link: nil, stopNote: nil)
    let cell = try #require(badge.field.cell)
    #expect(cell.expansionFrame(withFrame: badge.field.bounds, in: badge.field) == .zero)
    badge.hide()
  }

  @Test
  internal func aDraggedBadgeStaysWhereItWasDropped() throws {
    let badge = IntentionBadge()
    badge.show("15m · Draft", link: nil, stopNote: nil)
    let view = badge.clickView
    let window = badge.panel
    let start = window.frame
    view.mouseDown(with: try Self.mouse(.leftMouseDown, at: NSPoint(x: 5, y: 5), in: window))
    view.mouseDragged(with: try Self.mouse(.leftMouseDragged, at: NSPoint(x: -95, y: -45), in: window))
    view.mouseUp(with: try Self.mouse(.leftMouseUp, at: NSPoint(x: 5, y: 5), in: window))

    badge.show("14m · Draft the longer label", link: nil, stopNote: nil)
    #expect(window.frame.maxX == start.maxX - 100)
    #expect(window.frame.maxY == start.maxY - 50)
    badge.hide()
  }

  @Test
  internal func aDragDoesNotOpenTheLink() throws {
    let badge = IntentionBadge()
    badge.show("15m · DEV-1 Draft", link: URL(string: "https://example.com"), stopNote: nil)
    var clicks = 0
    badge.clickView.onClick = { clicks += 1 }
    let window = badge.panel
    badge.clickView.mouseDown(with: try Self.mouse(.leftMouseDown, at: NSPoint(x: 5, y: 5), in: window))
    badge.clickView.mouseDragged(with: try Self.mouse(.leftMouseDragged, at: NSPoint(x: 40, y: 5), in: window))
    badge.clickView.mouseUp(with: try Self.mouse(.leftMouseUp, at: NSPoint(x: 40, y: 5), in: window))
    #expect(clicks == 0)
    badge.clickView.mouseDown(with: try Self.mouse(.leftMouseDown, at: NSPoint(x: 5, y: 5), in: window))
    badge.clickView.mouseUp(with: try Self.mouse(.leftMouseUp, at: NSPoint(x: 5, y: 5), in: window))
    #expect(clicks == 1)
    badge.hide()
  }

  @Test
  internal func theTooltipShowsTheStopNoteUntilItIsGone() {
    let badge = IntentionBadge()
    badge.show("15m · Draft", link: nil, stopNote: "Parser half done")
    #expect(badge.field.toolTip == "15m · Draft\nWhere I stopped: Parser half done")
    badge.show("14m · Draft", link: nil, stopNote: nil)
    #expect(badge.field.toolTip == "14m · Draft")
    badge.hide()
  }
}
