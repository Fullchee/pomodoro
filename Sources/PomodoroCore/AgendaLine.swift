/// One event in the break lock's list of today's calendar.
public struct AgendaLine: Equatable, Sendable {
  /// The time and title, such as "9:00–9:30 AM Standup".
  public var text: String
  /// The event already ended, so the lock dims it.
  public var isPast: Bool

  /// Creates a line.
  public init(text: String, isPast: Bool) {
    self.text = text
    self.isPast = isPast
  }
}
