public import Foundation

/// A pointer drag on the Break lock's Day timeline, and the section it makes as the pointer moves.
///
/// Times snap to 5 minutes and stay between midnight and now: only time already past can hold work.
public struct DayDrag: Equatable, Sendable {
  /// What the drag holds.
  public enum Grip: Equatable, Sendable {
    /// Empty time: the drag draws a new section.
    case create
    /// A section's middle: the drag moves it and keeps its length.
    case move
    /// A section's top edge: the drag changes its start.
    case start
    /// A section's bottom edge: the drag changes its end.
    case end
  }

  /// A click on empty time without a drag makes a section this long.
  public static let clickMinutes = 25
  /// Points from a block's top or bottom edge that grab the edge instead of the block.
  public static let edgePoints = 5.0
  private static let snapSeconds = Double(snapMinutes * TimeUnits.secondsPerMinute)
  private static let snapMinutes = 5

  /// What the drag holds.
  public let grip: Grip
  /// The section as it was when the drag began.
  public let original: DaySection
  private let grabbed: Date
  private let dayStart: Date
  private let now: Date

  /// A click on empty time: a section starting there, cut short at now.
  public var clicked: DaySection {
    let length = Double(Self.clickMinutes * TimeUnits.secondsPerMinute)
    return resized(original, from: original.startedAt, to: min(original.startedAt.addingTimeInterval(length), now))
  }

  /// Begins a drag at `top` on `layout`: on an editable block's edge or middle, or on empty time.
  public init(at top: Double, on layout: DayLayout, sections: [DaySection]) {
    dayStart = layout.dayStart
    now = layout.now
    let pointer = Self.snap(layout.date(atTop: top), from: layout.dayStart)
    grabbed = pointer
    // The last drawn block is on top.
    let hit = layout.blocks.last { block in
      block.clientID != nil && top >= block.top && top <= block.top + block.height
    }
    if let hit, let section = sections.first(where: { $0.clientID == hit.clientID }) {
      original = section
      if top - hit.top <= Self.edgePoints {
        grip = .start
      } else if hit.top + hit.height - top <= Self.edgePoints {
        grip = .end
      } else {
        grip = .move
      }
      return
    }
    grip = .create
    let start = min(pointer, now.addingTimeInterval(-Self.snapSeconds))
    original = .added(task: "", label: "", startedAt: start, endedAt: start.addingTimeInterval(Self.snapSeconds))
  }

  private static func snap(_ date: Date, from dayStart: Date) -> Date {
    let steps = (date.timeIntervalSince(dayStart) / snapSeconds).rounded()
    return dayStart.addingTimeInterval(steps * snapSeconds)
  }

  /// The section with the pointer at `top` on `layout`.
  public func section(at top: Double, on layout: DayLayout) -> DaySection {
    let pointer = min(max(Self.snap(layout.date(atTop: top), from: dayStart), dayStart), now)
    let shortest = Self.snapSeconds
    switch grip {
    case .create:
      let low = min(original.startedAt, pointer)
      let high = max(original.startedAt, pointer)
      return resized(original, from: low, to: min(max(high, low.addingTimeInterval(shortest)), now))

    case .move:
      let length = original.endedAt.timeIntervalSince(original.startedAt)
      let wanted = original.startedAt.addingTimeInterval(pointer.timeIntervalSince(grabbed))
      let start = min(max(wanted, dayStart), now.addingTimeInterval(-length))
      return resized(original, from: start, to: start.addingTimeInterval(length))

    case .start:
      return resized(original, from: min(pointer, original.endedAt.addingTimeInterval(-shortest)), to: original.endedAt)

    case .end:
      let end = max(pointer, original.startedAt.addingTimeInterval(shortest))
      return resized(original, from: original.startedAt, to: end)
    }
  }

  /// A new section is planned for as long as it runs; an existing one keeps its plan.
  private func resized(_ section: DaySection, from start: Date, to end: Date) -> DaySection {
    var copy = section
    copy.startedAt = start
    copy.endedAt = end
    if grip == .create {
      copy.plannedMinutes = copy.actualMinutes
    }
    return copy
  }
}
