import AppKit

/// Top-left to bottom-right colors of the warning banner.
internal enum WarningGradient {
  private static let alpha: CGFloat = 0.94
  private static let calmTopRed: CGFloat = 0.17
  private static let calmTopGreen: CGFloat = 0.19
  private static let calmTopBlue: CGFloat = 0.24
  private static let calmBottomRed: CGFloat = 0.11
  private static let calmBottomGreen: CGFloat = 0.12
  private static let calmBottomBlue: CGFloat = 0.16
  private static let strongTopRed: CGFloat = 0.42
  private static let strongTopGreen: CGFloat = 0.30
  private static let strongTopBlue: CGFloat = 0.22
  private static let strongBottomRed: CGFloat = 0.27
  private static let strongBottomGreen: CGFloat = 0.20
  private static let strongBottomBlue: CGFloat = 0.24

  /// Muted slate, so a calm notice fades into the desktop.
  internal static let calm = [
    color(calmTopRed, calmTopGreen, calmTopBlue),
    color(calmBottomRed, calmBottomGreen, calmBottomBlue),
  ]
  /// Dusky amber instead of red: the last minute reads as different without catching a coworker's eye.
  internal static let strong = [
    color(strongTopRed, strongTopGreen, strongTopBlue),
    color(strongBottomRed, strongBottomGreen, strongBottomBlue),
  ]

  private static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGColor {
    NSColor(calibratedRed: red, green: green, blue: blue, alpha: alpha).cgColor
  }
}
