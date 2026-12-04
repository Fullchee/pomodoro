/// The app's report with each poll: input idle time, the call reading and the Mac's own Calendar.
public struct Activity: Codable, Equatable, Sendable {
  /// Input in the last minute makes the user active, which allows auto-start.
  public static let activeSeconds = 60

  /// Seconds since the last keyboard, mouse or trackpad input.
  public var idleSeconds: Int
  /// What the mic and camera are doing.
  public var call: CallReading
  /// Today's busy times from the Mac's Calendar, which only the login session can read.
  public var busy: BusyTimes
  /// Today's busy events from the Mac's Calendar with their titles, for Meeting patterns to match.
  public var busyEvents: [BusyEvent]

  /// Whether input came within the last `activeSeconds`.
  public var isActive: Bool { idleSeconds < Self.activeSeconds }

  /// Creates a report from idle time, a call reading and the Mac's Calendar.
  public init(idleSeconds: Int, call: CallReading, busy: BusyTimes = .unread, events: [CalendarEvent] = []) {
    self.idleSeconds = idleSeconds
    self.call = call
    self.busy = busy
    busyEvents = BusyEvent.busy(in: events)
  }

  /// Decodes a report, including one from an app built before it read the Mac's Calendar or its titles.
  ///
  /// The daemon can be updated before the app relaunches, and an unreadable poll leaves the app unattached.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    idleSeconds = try container.decode(Int.self, forKey: .idleSeconds)
    call = try container.decode(CallReading.self, forKey: .call)
    busy = try container.decodeIfPresent(BusyTimes.self, forKey: .busy) ?? .unread
    busyEvents = try container.decodeIfPresent([BusyEvent].self, forKey: .busyEvents) ?? []
  }
}
