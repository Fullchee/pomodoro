import PomodoroCore
import Testing

internal struct MenuGlyphTests {
  @Test(arguments: [
    (Phase.onBreak, MenuGlyph.locked), (.idle, .open), (.working, .open), (.warning, .open), (.callHold, .open),
    (.meetingHold, .open),
  ])
  internal func shackleShutsOnlyForTheBreak(phase: Phase, glyph: MenuGlyph) {
    #expect(MenuGlyph(phase: phase) == glyph)
  }
}
