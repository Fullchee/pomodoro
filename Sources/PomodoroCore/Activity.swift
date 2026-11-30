/// The app's report with each poll: input idle time, the call reading and the Mac's own Calendar.
public struct Activity: Codable, Equatable, Sendable {
  /// Input in the last minute makes the user active, which allows auto-start.
  public static let activeSeconds = 60

  /// Seconds since the last keyboard, mouse or trackpad input.
  public var idleSeconds: Int
  /// What the mic and camera are doing.
  public var call: CallReading
  /// Today's busy times from the Mac's Calendar, which only the login session can read.
  public var calendar: BusyTimes

  /// Whether input came within the last `activeSeconds`.
  public var isActive: Bool { idleSeconds < Self.activeSeconds }

  /// Creates a report from idle time, a call reading and the Mac's Calendar.
  public init(idleSeconds: Int, call: CallReading, calendar: BusyTimes = BusyTimes(day: "", source: .unknown)) {
    self.idleSeconds = idleSeconds
    self.call = call
    self.calendar = calendar
  }
}
