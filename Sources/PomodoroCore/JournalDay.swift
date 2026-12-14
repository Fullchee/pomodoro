public import Foundation

/// The Journal's Day runs midnight to midnight in Toronto.
public enum JournalDay {
  /// The Toronto time zone the Journal's Day uses.
  public static let timeZone: TimeZone = {
    guard let toronto = TimeZone(identifier: "America/Toronto") else {
      preconditionFailure("America/Toronto is in every macOS time zone database")
    }
    return toronto
  }()

  /// A Gregorian calendar in Toronto time, for Day boundaries and clock hours.
  public static let calendar: Calendar = {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = timeZone
    return gregorian
  }()

  private static let format = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day()

  /// The Toronto Day a date falls on, as `yyyy-MM-dd`.
  public static func of(_ date: Date) -> String {
    date.formatted(format)
  }
}
