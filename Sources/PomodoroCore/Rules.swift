/// Every rule from the spec's rules table. `static` constants are fixed: no setting or password changes them.
/// Instance properties are settings behind the settings password; see `Settings.swift`.
public struct Rules: Codable, Equatable, Sendable {
  /// Fixed. The 45-minute cap is the point of the app, so nothing may raise it.
  public static let sectionMinutes: ClosedRange<Int> = 10...45
  /// Fixed. Manual, auto-started and offline sections run this long.
  public static let defaultSectionMinutes = 25
  /// Fixed. Auto-start fires within a second of input, so `pomo plan` may replace an auto-started section this early.
  /// It stays below the shortest section, so a takeover never ends a section in the past.
  public static let autoStartTakeoverMinutes = 5

  public var shortBreakMinutes = 5
  public var longBreakMinutes = 10
  /// Sections up to this length get the short break.
  public var shortBreakMaxSectionMinutes = 30

  public var warningMinutes = 5
  public var strongWarningMinutes = 1
  public var countdownSeconds = 10

  public var callDelayCapMinutes = 30
  public var checkInIntervalHours = 2
  public var stormOrRainCapMinutes = 25
  public var tamperPenaltyMinutes = 5
  public var tamperPenaltyCapMinutes = 30
  public var calendarGapMinutes = 5

  public init() {}

  public func breakLength(afterSectionMinutes minutes: Int) -> Duration {
    .seconds(60 * (minutes <= shortBreakMaxSectionMinutes ? shortBreakMinutes : longBreakMinutes))
  }
}
