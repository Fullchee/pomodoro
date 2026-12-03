public import Foundation

/// A calendar event typed on the break lock, ready to save to the Mac's Calendar.
public struct EventDraft: Equatable, Sendable {
  // swiftlint:disable no_magic_numbers - the list is the constant
  /// The lengths the lock offers, in minutes.
  public static let minuteChoices = [15, 30, 45, 60, 90, 120]
  // swiftlint:enable no_magic_numbers
  /// The length the lock picks first; one of `minuteChoices`.
  public static let defaultMinutes = 30
  /// New events start on a quarter hour.
  private static let startStepMinutes = 15
  private static let startStep = TimeInterval(startStepMinutes * TimeUnits.secondsPerMinute)

  /// The trimmed title.
  public var title: String
  /// When the event starts.
  public var start: Date
  /// When the event ends.
  public var end: Date

  /// Nil when the title is blank.
  public init?(title: String, start: Date, minutes: Int) {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      return nil
    }
    self.title = trimmed
    self.start = start
    end = start.addingTimeInterval(TimeInterval(minutes * TimeUnits.secondsPerMinute))
  }

  /// The next quarter hour at or after `now`; Toronto's offsets are whole hours, so UTC quarters match its own.
  public static func defaultStart(after now: Date) -> Date {
    Date(timeIntervalSince1970: (now.timeIntervalSince1970 / startStep).rounded(.up) * startStep)
  }
}
