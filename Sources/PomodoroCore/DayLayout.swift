public import Foundation

/// Where the Break lock's Day timeline draws each hour, section and the now line, in points from its top.
///
/// The hours run from midnight, so a section can be added anywhere in the day, to one past now or the last block.
public struct DayLayout: Equatable, Sendable {
  /// The next section of the plan, drawn striped after the break.
  public struct Upcoming: Equatable, Sendable {
    /// The section's label.
    public var label: String
    /// The plan's task.
    public var task: String
    /// When the break ends and the section starts.
    public var start: Date
    /// Its planned length.
    public var minutes: Int

    internal init(label: String, task: String, start: Date, minutes: Int) {
      self.label = label
      self.task = task
      self.start = start
      self.minutes = minutes
    }

    /// The plan's section after the break, starting when the break ends; nil off a break or after a plan's last one.
    internal init?(after status: Status, breakEndsAt: Date) {
      guard status.phase == .onBreak, let next = status.nextLabel, let length = status.nextMinutes,
        let section = status.section
      else { return nil }
      self.init(label: next, task: section.task, start: breakEndsAt, minutes: length)
    }
  }

  /// How a block is drawn.
  public enum Kind: Equatable, Sendable {
    case done
    case missed
    case upcoming
  }

  /// One section as a rounded block.
  public struct Block: Equatable, Sendable {
    /// The section's ID; nil for the upcoming block, which can't be edited.
    public var clientID: String?
    /// How the block is drawn.
    public var kind: Kind
    /// Its top edge.
    public var top: Double
    /// Its height, at least `minimumBlockHeight`.
    public var height: Double
    /// The start time, such as "1:14 PM".
    public var start: String
    /// The section's label, drawn bold.
    public var label: String
    /// The plan's task, drawn below the label.
    public var task: String
    /// The length, such as "40min".
    public var length: String
  }

  /// One hour mark with its grid line.
  public struct Hour: Equatable, Sendable {
    /// The grid line's position.
    public var top: Double
    /// The label, such as "01:00 PM".
    public var text: String
  }

  /// A block never draws shorter than this, so its label stays readable.
  public static let minimumBlockHeight = 14.0

  private static let hoursAfter = 1.0
  private static let secondsPerHour = Double(TimeUnits.minutesPerHour * TimeUnits.secondsPerMinute)
  private static let noonHour = 12
  private static let hourDigits = 2
  private static let nowFromTop = 0.75

  /// The full height of the timeline.
  public var height: Double
  /// Each hour mark, top to bottom.
  public var hours: [Hour]
  /// Each section by start time, the upcoming one last.
  public var blocks: [Block]
  /// The now line's position.
  public var nowTop: Double
  /// The now pill's text, such as "1:42 PM".
  public var nowText: String
  /// Midnight, at the top.
  public var dayStart: Date
  /// Now, rounded down to the minute.
  public var now: Date
  private var pointsPerSecond: Double

  /// Lays out today's sections around `now` at `pointsPerHour`.
  ///
  /// Now and the upcoming start round down to the minute, so a layout redrawn every tick only changes once a minute.
  public init(sections: [DaySection], upcoming rawUpcoming: Upcoming?, now rawNow: Date, pointsPerHour: Double) {
    now = Self.minute(rawNow)
    var upcoming = rawUpcoming
    upcoming?.start = Self.minute(rawUpcoming?.start ?? rawNow)
    let calendar = JournalDay.calendar
    dayStart = calendar.startOfDay(for: now)
    let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
    let upcomingEnd = upcoming.map { $0.start.addingTimeInterval(Double($0.minutes * TimeUnits.secondsPerMinute)) }
    let latest =
      ([now.addingTimeInterval(Self.hoursAfter * Self.secondsPerHour)] + sections.map(\.endedAt))
      .max() ?? now
    let first = dayStart
    let last = Self.hourCeiling(min(max(latest, upcomingEnd ?? latest), dayEnd))
    let scale = pointsPerHour / Self.secondsPerHour
    pointsPerSecond = scale
    func top(_ date: Date) -> Double { max(date.timeIntervalSince(first), 0) * scale }

    height = top(last)
    hours = stride(from: 0, to: last.timeIntervalSince(first), by: Self.secondsPerHour).map { offset in
      let hour = first.addingTimeInterval(offset)
      return Hour(top: top(hour), text: Self.hourText(hour))
    }
    var drawn = sections.map { section in
      Block(
        clientID: section.clientID,
        kind: section.outcome == .missed ? .missed : .done,
        top: top(section.startedAt),
        height: max((top(section.endedAt) - top(section.startedAt)), Self.minimumBlockHeight),
        start: Agenda.clock(section.startedAt),
        label: section.label,
        task: section.task,
        length: Self.lengthText(section.actualMinutes)
      )
    }
    if let upcoming, let upcomingEnd {
      drawn.append(
        Block(
          clientID: nil,
          kind: .upcoming,
          top: top(upcoming.start),
          height: max(top(upcomingEnd) - top(upcoming.start), Self.minimumBlockHeight),
          start: Agenda.clock(upcoming.start),
          label: upcoming.label,
          task: upcoming.task,
          length: Self.lengthText(upcoming.minutes)
        )
      )
    }
    blocks = drawn
    nowTop = top(now)
    nowText = Agenda.clock(now)
  }

  /// "01:00 PM": the hour column pads to two digits.
  internal static func hourText(_ date: Date) -> String {
    let hour = JournalDay.calendar.component(.hour, from: date)
    let twelveHour = hour.isMultiple(of: noonHour) ? noonHour : hour % noonHour
    let digits = String(twelveHour)
    let padded = String(repeating: "0", count: Self.hourDigits - digits.count) + digits
    return "\(padded):00 \(hour < noonHour ? "AM" : "PM")"
  }

  private static func minute(_ date: Date) -> Date {
    let seconds = Double(TimeUnits.secondsPerMinute)
    let minutes = (date.timeIntervalSinceReferenceDate / seconds).rounded(.down)
    return Date(timeIntervalSinceReferenceDate: minutes * seconds)
  }

  private static func lengthText(_ minutes: Int) -> String {
    "\(minutes)min"
  }

  private static func hourFloor(_ date: Date) -> Date {
    JournalDay.calendar.dateInterval(of: .hour, for: date)?.start ?? date
  }

  private static func hourCeiling(_ date: Date) -> Date {
    let floor = hourFloor(date)
    return floor == date ? date : floor.addingTimeInterval(secondsPerHour)
  }

  /// The time at `top` points from the top: the inverse of where blocks are drawn.
  public func date(atTop top: Double) -> Date {
    dayStart.addingTimeInterval(top / pointsPerSecond)
  }

  /// Where `date` is drawn, in points from the top.
  public func top(of date: Date) -> Double {
    date.timeIntervalSince(dayStart) * pointsPerSecond
  }

  /// The scroll offset that shows the hours before now, with now three quarters of the way down.
  public func scrollTop(visibleHeight: Double) -> Double {
    min(max(nowTop - visibleHeight * Self.nowFromTop, 0), max(height - visibleHeight, 0))
  }
}
