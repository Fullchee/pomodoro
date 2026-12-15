public import Foundation

/// One event from the Mac's own Calendar, as the app reads it.
public struct CalendarEvent: Equatable, Sendable {
  /// EventKit's identifier, which the lock uses to delete the event; empty when EventKit has none.
  public var id: String
  /// The event's name; EventKit returns an empty one for an untitled event.
  public var title: String
  /// When the event starts.
  public var start: Date
  /// When the event ends.
  public var end: Date
  /// All-day events mark days, like holidays and birthdays, not time away from the Mac.
  public var isAllDay: Bool
  /// The event's availability is Free.
  public var showsAsFree: Bool
  /// The user declined the invitation.
  public var isDeclined: Bool
  /// The organizer cancelled the event.
  public var isCanceled: Bool
  /// The name of the Calendar account the event is in, as Calendar's sidebar shows it.
  public var account: String

  /// Whether the event keeps the user away from a section.
  public var isBusy: Bool {
    !isAllDay && !showsAsFree && !isDeclined && !isCanceled && start < end
      && account.lowercased().hasSuffix(Rules.busyAccountDomain)
  }

  /// Creates an event from what EventKit reports.
  public init(
    title: String,
    start: Date,
    end: Date,
    isAllDay: Bool,
    showsAsFree: Bool,
    isDeclined: Bool,
    isCanceled: Bool,
    account: String,
    id: String = ""
  ) {
    self.id = id
    self.title = title
    self.start = start
    self.end = end
    self.isAllDay = isAllDay
    self.showsAsFree = showsAsFree
    self.isDeclined = isDeclined
    self.isCanceled = isCanceled
    self.account = account
  }
}
