public import Foundation

/// A busy event from the Mac's Calendar with its title, so a Meeting pattern can match it.
///
/// The Journal's busy times have no titles, so only the Mac's Calendar can make a Held meeting.
public struct BusyEvent: Codable, Equatable, Sendable {
  /// The event's name.
  public var title: String
  /// When the event starts.
  public var start: Date
  /// When the event ends.
  public var end: Date
  /// The name of the Calendar account the event is in.
  public var account: String

  /// Creates a busy event from its title, start, end and account.
  public init(title: String, start: Date, end: Date, account: String = "") {
    self.title = title
    self.start = start
    self.end = end
    self.account = account
  }

  /// Decodes an event, including one from an app built before it sent the account.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    title = try container.decode(String.self, forKey: .title)
    start = try container.decode(Date.self, forKey: .start)
    end = try container.decode(Date.self, forKey: .end)
    account = try container.decodeIfPresent(String.self, forKey: .account) ?? ""
  }

  /// The busy ones among the Mac's Calendar events, by the same rules as busy times.
  public static func busy(in events: [CalendarEvent]) -> [Self] {
    events.filter(\.isBusy).map { Self(title: $0.title, start: $0.start, end: $0.end, account: $0.account) }
  }

  /// In one of the Busy accounts, ignoring case.
  internal func isIn(accounts: [String]) -> Bool {
    accounts.contains { $0.caseInsensitiveCompare(account) == .orderedSame }
  }

  /// On at `now`, with a title that contains one of the Meeting patterns, ignoring case.
  internal func isHeldMeeting(at now: Date, patterns: [String]) -> Bool {
    start <= now && now < end && patterns.contains { title.range(of: $0, options: .caseInsensitive) != nil }
  }
}
