import PomodoroCore

extension Activity {
  /// Past the auto-start window but short of the idle time that rests a section.
  private static let quietIdleSeconds = 120

  /// Attached, but neither active (no auto-start) nor idle long enough to rest a section.
  internal static let quiet = Activity(idleSeconds: quietIdleSeconds, call: .noCall)
  /// Attached and quiet, with Zoom on the mic.
  internal static let onZoom = Activity(idleSeconds: quiet.idleSeconds, call: .zoom)
}
