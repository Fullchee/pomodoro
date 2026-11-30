import Foundation

/// The timeline as of the last change, so a daemon restart can't end a section or break.
///
/// Monotonic instants reset at boot, so the timeline only restores within the boot that saved it.
public struct SavedTimeline: Codable, Equatable, Sendable {
  /// The boot that saved the timeline.
  public var bootSession: String
  /// The clock's sleep total when the timeline was saved.
  public var totalSleepNanoseconds: Int64
  /// The saved timeline.
  public var timeline: Timeline

  /// Creates a saved timeline for the given boot.
  public init(bootSession: String, totalSleepNanoseconds: Int64, timeline: Timeline) {
    self.bootSession = bootSession
    self.totalSleepNanoseconds = totalSleepNanoseconds
    self.timeline = timeline
  }
}
