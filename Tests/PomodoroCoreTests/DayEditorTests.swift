import Foundation
import Testing

@testable import PomodoroCore

/// Now is 1:00 PM in Toronto; at 60 points an hour, one minute is one point and 9:00 AM sits at 540.
@Suite
internal struct DayEditorTests {
  private static let code = DaySection(
    clientID: "code",
    task: "Ship",
    label: "Code",
    plannedMinutes: 25,
    startedAt: minutes(360),
    endedAt: minutes(390),
    outcome: .done
  )
  private static let layout = DayLayout(sections: [code], upcoming: nil, now: minutes(600), pointsPerHour: 60)

  private static func editor() -> DayEditor {
    DayEditor(sections: [code])
  }

  private static func times(_ section: DaySection?) -> [String] {
    guard let section else {
      return []
    }
    return [Agenda.clock(section.startedAt), Agenda.clock(section.endedAt)]
  }

  /// Presses at `from`, drags to each of `path` and releases at the last point, or at `from` for a click.
  private static func gesture(_ editor: inout DayEditor, from: Double, path: [Double] = []) -> DayEditor.Release? {
    editor.press(at: from, on: layout)
    for top in path {
      editor.drag(to: top, on: layout)
    }
    return editor.release(at: path.last ?? from, on: layout)
  }

  @Test
  internal func aMovedSectionSavesOnRelease() {
    var editor = Self.editor()
    let release = Self.gesture(&editor, from: 555, path: [585, 615])
    #expect(release?.savesNow == true)
    #expect(release?.isNew == false)
    #expect(Self.times(release?.section) == ["10:00 AM", "10:30 AM"])
    #expect(editor.selectedID == "code")
  }

  @Test
  internal func aDrawnSectionWaitsForALabelThenSavesWithIt() {
    var editor = Self.editor()
    let release = Self.gesture(&editor, from: 660, path: [600])
    #expect(release?.savesNow == false)
    #expect(release?.isNew == true)
    #expect(Self.times(release?.section) == ["10:00 AM", "11:00 AM"])
    let saved = editor.save(label: "Review", task: "PR")
    #expect(saved?.label == "Review" && saved?.task == "PR")
    #expect(Self.times(saved) == ["10:00 AM", "11:00 AM"])
  }

  @Test
  internal func aNewSectionHasNothingToDelete() {
    var editor = Self.editor()
    _ = Self.gesture(&editor, from: 660)
    #expect(editor.delete() == nil)
  }

  @Test
  internal func aClickOnASectionOpensItUnchangedAndCanDeleteIt() {
    var editor = Self.editor()
    let release = Self.gesture(&editor, from: 555)
    #expect(release == DayEditor.Release(section: Self.code, isNew: false, savesNow: false))
    #expect(editor.delete() == "code")
  }

  @Test
  internal func aClickOnEmptyTimeOpensA25MinuteNewSection() {
    var editor = Self.editor()
    let release = Self.gesture(&editor, from: 482)
    #expect(release?.isNew == true && release?.savesNow == false)
    #expect(Self.times(release?.section) == ["8:00 AM", "8:25 AM"])
  }

  @Test
  internal func theDraftDrawsLastInPlaceOfItsSavedCopy() {
    var editor = Self.editor()
    editor.press(at: 555, on: Self.layout)
    let moved = editor.drag(to: 615, on: Self.layout)
    #expect(editor.shown.count == 1)
    #expect(editor.shown.last == moved)
    #expect(Self.times(editor.shown.last) == ["10:00 AM", "10:30 AM"])
  }

  @Test
  internal func cancelDropsTheDraftAndSavesNothing() {
    var editor = Self.editor()
    _ = Self.gesture(&editor, from: 555, path: [615])
    editor.cancel()
    #expect(editor.shown == [Self.code])
    #expect(editor.selectedID == nil)
    #expect(editor.save(label: "Code", task: "Ship") == nil)
    #expect(editor.delete() == nil)
  }

  @Test
  internal func theDaemonsAnswerReplacesTheSectionsAndClosesTheEditor() {
    var editor = Self.editor()
    _ = Self.gesture(&editor, from: 660, path: [600])
    let answer = [Self.code, DaySection.added(task: "", label: "New", startedAt: minutes(420), endedAt: minutes(480))]
    editor.saved(answer)
    #expect(editor.shown == answer)
    #expect(editor.selectedID == nil)
  }

  @Test
  internal func withoutAPressDragAndReleaseDoNothing() {
    var editor = Self.editor()
    #expect(editor.drag(to: 600, on: Self.layout) == nil)
    #expect(editor.release(at: 600, on: Self.layout) == nil)
    #expect(editor.shown == [Self.code])
  }

  @Test
  internal func aReleaseEndsTheGesture() {
    var editor = Self.editor()
    _ = Self.gesture(&editor, from: 555, path: [615])
    #expect(editor.drag(to: 700, on: Self.layout) == nil)
    #expect(editor.release(at: 700, on: Self.layout) == nil)
  }
}
