import Foundation

/// One unit of work.
///
/// JSON shape matches `pomo plan`: `{"label": "...", "minutes": 20}`.
public struct PlannedSection: Codable, Equatable, Sendable {
  /// What the section works on.
  public var label: String
  /// How long the section runs, in minutes.
  public var minutes: Int

  /// Creates a section from a label and length.
  public init(label: String, minutes: Int) {
    self.label = label
    self.minutes = minutes
  }
}
