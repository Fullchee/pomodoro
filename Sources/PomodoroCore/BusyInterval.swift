public import Foundation

/// One busy stretch on the calendar.
public struct BusyInterval: Codable, Equatable, Sendable {
  /// When the busy stretch starts.
  public var start: Date
  /// When the busy stretch ends.
  public var end: Date

  /// Creates a busy stretch from its start and end.
  public init(start: Date, end: Date) {
    self.start = start
    self.end = end
  }
}
