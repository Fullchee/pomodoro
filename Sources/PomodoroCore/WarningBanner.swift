/// What the warning panel draws, and whether a sound goes with it.
public struct WarningBanner: Equatable, Sendable {
  /// How strong the banner looks.
  public let level: WarningLevel
  /// The banner's one line.
  public let text: String
  /// Whether the banner offers to start the Break now.
  public let offersStoppingPoint: Bool
  /// True only on the render that first reaches the urgent level.
  public let playsSound: Bool
}
