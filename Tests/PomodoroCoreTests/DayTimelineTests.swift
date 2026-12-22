import Foundation
import Testing

@testable import PomodoroCore

/// Now is 3:00 AM in Toronto; at 60 points an hour, one minute is one point and Code runs from 60 to 90.
@MainActor
@Suite
internal struct DayTimelineTests {
  private static let code = DaySection(
    clientID: "code",
    task: "Ship",
    label: "Code",
    plannedMinutes: 25,
    startedAt: minutes(-120),
    endedAt: minutes(-90),
    outcome: .done
  )

  private let daemon: Harness
  private let transport: HeldTransport
  private let timeline: DayTimeline

  private var blocks: [String] {
    timeline.layout?.blocks.map { "\($0.start) \($0.length) \($0.label)" } ?? []
  }

  internal init() async throws {
    daemon = try Harness()
    transport = HeldTransport(InProcessTransport(service: daemon.service, connection: Harness.appConnection))
    timeline = DayTimeline(daemon: DaemonClient(transport: transport), clock: daemon.fakeClock, pointsPerHour: 60)
    _ = await daemon.app(.saveSection(Self.code))
  }

  @discardableResult
  private func show() -> Task<Void, Never>? {
    timeline.show(DaemonView(), breakLeft: nil, at: daemon.host.wallClock)
  }

  /// Presses at `from`, drags to each of `path` and releases at the last point, or at `from` for a click.
  @discardableResult
  private func gesture(from: Double, path: [Double] = []) -> Task<Void, Never>? {
    timeline.pointer(.press, at: from)
    for top in path {
      timeline.pointer(.drag, at: top)
    }
    return timeline.pointer(.release, at: path.last ?? from)
  }

  private func savedLabels() async -> [String] {
    guard case .today(let sections) = await daemon.app(.today) else {
      Issue.record("today answered something else")
      return []
    }
    return sections.map(\.label)
  }

  @Test
  internal func showingReadsTheDayAtMostTwiceAMinute() async {
    await show()?.value
    #expect(blocks == ["1:00 AM 30min Code"])
    daemon.fakeClock.advance(by: .seconds(29))
    #expect(show() == nil)
    daemon.fakeClock.advance(by: .seconds(1))
    #expect(show() != nil)
  }

  @Test
  internal func theBreakLockStripesThePlansNextSection() async {
    let sections = [PlannedSection(label: "Design", minutes: 10), PlannedSection(label: "Test", minutes: 25)]
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.plan(Plan(task: "Ship", sections: sections)))
    daemon.fakeClock.advance(by: .seconds(600))
    var daemonView = DaemonView()
    daemonView.apply(await daemon.app(.status), at: daemon.fakeClock.now)
    timeline.show(daemonView, breakLeft: .seconds(300), at: daemon.host.wallClock)
    #expect(blocks == ["3:15 AM 25min Test"])
    timeline.show(daemonView, breakLeft: nil, at: daemon.host.wallClock)
    #expect(blocks.isEmpty)
  }

  @Test
  internal func aMovedSectionSavesOnRelease() async {
    await show()?.value
    let saving = gesture(from: 75, path: [105, 135])
    #expect(blocks == ["2:00 AM 30min Code"])
    #expect(timeline.open?.section.clientID == "code" && timeline.open?.isNew == false)
    await saving?.value
    #expect(timeline.open == nil)
    #expect(blocks == ["2:00 AM 30min Code"])
  }

  @Test
  internal func aDrawnSectionWaitsForALabelThenSavesWithIt() async {
    await show()?.value
    #expect(gesture(from: 170, path: [110]) == nil)
    #expect(timeline.open?.isNew == true)
    #expect(blocks == ["1:00 AM 30min Code", "1:50 AM 60min "])
    await timeline.save(label: "Review", task: "PR")?.value
    #expect(timeline.open == nil)
    #expect(blocks == ["1:00 AM 30min Code", "1:50 AM 60min Review"])
    #expect(await savedLabels() == ["Code", "Review"])
  }

  @Test
  internal func aClickOnEmptyTimeOpensA25MinuteNewSectionWithNothingToDelete() async {
    await show()?.value
    #expect(gesture(from: 122) == nil)
    #expect(timeline.open?.isNew == true)
    #expect(blocks.last == "2:00 AM 25min ")
    #expect(timeline.delete() == nil)
  }

  @Test
  internal func aClickOnASectionOpensItUnchangedAndCanDeleteIt() async {
    await show()?.value
    #expect(gesture(from: 75) == nil)
    #expect(timeline.open == DayTimeline.OpenSection(section: Self.code, isNew: false, refusal: nil))
    await timeline.delete()?.value
    #expect(timeline.open == nil)
    #expect(blocks.isEmpty)
    #expect(await savedLabels().isEmpty)
  }

  @Test
  internal func cancelDropsTheDraftAndSavesNothing() async {
    await show()?.value
    gesture(from: 170, path: [110])
    timeline.cancel()
    #expect(timeline.open == nil)
    #expect(blocks == ["1:00 AM 30min Code"])
    #expect(timeline.save(label: "Review", task: "") == nil)
    #expect(timeline.delete() == nil)
  }

  @Test
  internal func withoutAPressDragAndReleaseDoNothing() async {
    await show()?.value
    timeline.pointer(.drag, at: 120)
    #expect(timeline.pointer(.release, at: 120) == nil)
    #expect(timeline.open == nil)
    #expect(blocks == ["1:00 AM 30min Code"])
  }

  @Test
  internal func aReleaseEndsTheGesture() async {
    await show()?.value
    gesture(from: 170, path: [110])
    timeline.pointer(.drag, at: 20)
    #expect(timeline.pointer(.release, at: 20) == nil)
    #expect(blocks.last == "1:50 AM 60min ")
  }

  @Test
  internal func aRefusedSaveKeepsTheDraftAndSaysWhyUntilAnotherSectionOpens() async throws {
    await show()?.value
    gesture(from: 170, path: [110])
    daemon.host.moveWallClock(by: -7_200)
    await timeline.save(label: "Review", task: "")?.value
    let refusal = try #require(timeline.open?.refusal)
    #expect(refusal.hasPrefix("Section not saved:"))
    #expect(blocks.last == "1:50 AM 60min ")
    gesture(from: 75)
    #expect(timeline.open?.refusal == nil)
  }

  @Test
  internal func aReadThatStartedBeforeASaveNeverReplacesItsAnswer() async {
    transport.holdNext()
    let reading = show()
    await transport.held()
    gesture(from: 170, path: [110])
    await timeline.save(label: "Review", task: "")?.value
    transport.release()
    await reading?.value
    #expect(blocks == ["1:00 AM 30min Code", "1:50 AM 60min Review"])
  }

  @Test
  internal func anOlderSavesAnswerNeverReplacesANewerOne() async {
    await show()?.value
    transport.holdNext()
    let older = gesture(from: 75, path: [135])
    await transport.held()
    gesture(from: 20)
    await timeline.save(label: "Review", task: "")?.value
    gesture(from: 20)
    transport.release()
    await older?.value
    #expect(blocks.count == 2)
    #expect(timeline.open?.section.label == "Review")
  }

  @Test
  internal func anIgnoredReadIsAskedAgainAtOnce() async {
    transport.holdNext()
    let reading = show()
    await transport.held()
    gesture(from: 170, path: [110])
    daemon.host.moveWallClock(by: -7_200)
    await timeline.save(label: "Review", task: "")?.value
    transport.release()
    await reading?.value
    timeline.cancel()
    #expect(blocks.isEmpty)
    daemon.host.moveWallClock(by: 7_200)
    await show()?.value
    #expect(blocks == ["1:00 AM 30min Code"])
  }

  @Test
  internal func aResetClosesTheEditorAndTheNextLockReadsAtOnce() async {
    await show()?.value
    gesture(from: 170, path: [110])
    timeline.reset()
    #expect(timeline.layout == nil)
    #expect(timeline.open == nil)
    #expect(show() != nil)
    #expect(blocks == ["1:00 AM 30min Code"])
  }

  @Test
  internal func everyChangeTellsTheView() async {
    var changes = 0
    timeline.onChange = { changes += 1 }
    let reading = show()
    #expect(changes == 1)
    await reading?.value
    #expect(changes == 2)
    timeline.reset()
    #expect(changes == 3)
  }
}
