import Foundation

/// The Extensions left: `Rules.extensionsPerDay` each Journal Day, in work hours only.
///
/// It counts only the newest Journal Day an Extension ran on.
/// Any earlier Day has none left, so moving the clock back can't reset the count.
internal struct ExtensionAllowance: Codable, Equatable, Sendable {
  /// `yyyy-MM-dd`; empty before the first Extension, which sorts before every Day.
  private var day = ""
  private var count = 0

  /// Starts with no Extension spent.
  internal init() {
    // Nothing spent yet.
  }

  /// Why an Extension can't run now, or nil when it can.
  internal func refusal(at now: Date, rules: Rules, timelineIdle: Bool) -> DaemonError? {
    if timelineIdle {
      return .notWorking
    }
    if !rules.isWorkHours(at: now) {
      return .outsideWorkHours(startHour: rules.workDayStartHour, endHour: rules.workDayEndHour)
    }
    if left(at: now) == 0 {
      return .noExtensionsLeft
    }
    return nil
  }

  internal func left(at now: Date) -> Int {
    Rules.extensionsPerDay - spent(on: JournalDay.of(now))
  }

  internal mutating func spend(at now: Date) {
    precondition(left(at: now) > 0, "extend checks refusal before it spends")
    let today = JournalDay.of(now)
    count = spent(on: today) + 1
    day = today
  }

  private func spent(on today: String) -> Int {
    if day < today {
      return 0
    }
    return day == today ? count : Rules.extensionsPerDay
  }
}
