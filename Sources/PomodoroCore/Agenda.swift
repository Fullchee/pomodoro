public import Foundation

/// Today's calendar as the break lock lists it.
public enum Agenda {
  /// What an event with no title shows.
  public static let untitled = "(No title)"

  private static let hourFormat: Date.FormatStyle = {
    var style = Date.FormatStyle(locale: Locale(identifier: "en_US_POSIX"), timeZone: JournalDay.timeZone)
    style = style.hour(.defaultDigits(amPM: .omitted)).minute(.twoDigits)
    return style
  }()

  private static let noonHour = 12

  private static let torontoCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = JournalDay.timeZone
    return calendar
  }()

  /// All-day events first, then by start; declined and canceled events are left out.
  public static func lines(events: [CalendarEvent], now: Date) -> [AgendaLine] {
    events
      .filter { !$0.isDeclined && !$0.isCanceled }
      .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
      .map { event in
        let title = event.title.isEmpty ? untitled : event.title
        return AgendaLine(text: "\(time(of: event)) \(title)", isPast: !event.isAllDay && event.end <= now)
      }
  }

  /// "9:00–9:30 AM", or "11:30 AM–12:30 PM" when the event crosses noon.
  private static func time(of event: CalendarEvent) -> String {
    guard !event.isAllDay else {
      return "All day"
    }
    let startMeridiem = meridiem(event.start)
    let endMeridiem = meridiem(event.end)
    let start = event.start.formatted(hourFormat)
    let end = "\(event.end.formatted(hourFormat)) \(endMeridiem)"
    return startMeridiem == endMeridiem ? "\(start)–\(end)" : "\(start) \(startMeridiem)–\(end)"
  }

  private static func meridiem(_ date: Date) -> String {
    torontoCalendar.component(.hour, from: date) < noonHour ? "AM" : "PM"
  }
}
