public import Foundation

/// Today's calendar as the break lock lists it.
public enum Agenda {
  /// What an event with no title shows.
  public static let untitled = "(No title)"

  /// A timed event stays listed this long after it ends.
  public static let pastKeep: TimeInterval = 3_600

  private static let noonHour = 12
  private static let minuteDigits = 2

  /// All-day events first, then by start; declined, canceled and over-an-hour-old events are left out.
  public static func lines(events: [CalendarEvent], now: Date) -> [AgendaLine] {
    events
      .filter { !$0.isDeclined && !$0.isCanceled }
      .filter { $0.isAllDay || $0.end > now - pastKeep }
      .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
      .map { event in
        let title = event.title.isEmpty ? untitled : event.title
        let isPast = !event.isAllDay && event.end <= now
        return AgendaLine(id: event.id, text: "\(time(of: event)) \(title)", isPast: isPast)
      }
  }

  /// The lock's clock, such as "9:05 AM".
  public static func clock(_ date: Date) -> String {
    "\(clockTime(date)) \(meridiem(date))"
  }

  /// "9:00–9:30 AM", or "11:30 AM–12:30 PM" when the event crosses noon.
  private static func time(of event: CalendarEvent) -> String {
    guard !event.isAllDay else {
      return "All day"
    }
    let startMeridiem = meridiem(event.start)
    let endMeridiem = meridiem(event.end)
    let start = clockTime(event.start)
    let end = "\(clockTime(event.end)) \(endMeridiem)"
    return startMeridiem == endMeridiem ? "\(start)–\(end)" : "\(start) \(startMeridiem)–\(end)"
  }

  /// "9:00", never "09:00": `Date.FormatStyle` pads the hour on some ICU versions.
  private static func clockTime(_ date: Date) -> String {
    let parts = JournalDay.calendar.dateComponents([.hour, .minute], from: date)
    let hour = (parts.hour ?? 0) % noonHour
    let minute = String(parts.minute ?? 0)
    let paddedMinute = String(repeating: "0", count: minuteDigits - minute.count) + minute
    return "\(hour == 0 ? noonHour : hour):\(paddedMinute)"
  }

  private static func meridiem(_ date: Date) -> String {
    JournalDay.calendar.component(.hour, from: date) < noonHour ? "AM" : "PM"
  }
}
