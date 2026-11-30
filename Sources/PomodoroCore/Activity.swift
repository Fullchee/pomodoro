/// The app's report with each poll: input idle time and the call reading.
public struct Activity: Codable, Equatable, Sendable {
  /// Input in the last minute makes the user active, which allows auto-start.
  public static let activeSeconds = 60

  /// Seconds since the last keyboard, mouse or trackpad input.
  public var idleSeconds: Int
  /// What the mic and camera are doing.
  public var call: CallReading

  /// Whether input came within the last `activeSeconds`.
  public var isActive: Bool { idleSeconds < Self.activeSeconds }

  /// Creates a report from idle time and a call reading.
  public init(idleSeconds: Int, call: CallReading) {
    self.idleSeconds = idleSeconds
    self.call = call
  }
}
