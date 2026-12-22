/// What the daemon keeps on disk: its timeline, its config and the Journal queue.
internal struct SavedState: Equatable, Sendable {
  /// Sleep shorter than this is read noise between the two mach clocks.
  internal static let minimumSleep = Duration.seconds(1)

  internal var timeline = Timeline()
  internal var config = DaemonConfig()
  internal var journal = JournalSync()
  /// The clock's sleep total that `timeline` has already counted.
  internal var totalSleep = Duration.zero
  /// The password hash can't be trusted, so every password-guarded request is refused.
  internal var configLost = false
  /// The timeline an earlier boot left on disk.
  ///
  /// Every restore returns it again until a save that clears it.
  internal var earlierBoot: Timeline?
}
