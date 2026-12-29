/// Why a settings change was refused.
public enum SettingsError: Error, Codable, Equatable, Sendable, CustomStringConvertible {
  case aboveMaximum(String, maximum: Int)
  case notPositive(String)
  case outOfOrder(earlier: String, later: String)
  case outOfSectionRange(String)
  case pastMidnight(String)
  case unknown(String)

  /// A message naming the setting and the rule it broke.
  public var description: String {
    switch self {
    case .unknown(let name):
      "No setting named \(name). Settings: \(Rules.settingNames.joined(separator: ", "))."

    case .notPositive(let name):
      "\(name) must be at least 1."

    case .aboveMaximum(let name, let maximum):
      "\(name) must be at most \(maximum)."

    case .outOfSectionRange(let name):
      "\(name) must be \(Rules.sectionMinutes.lowerBound)-\(Rules.sectionMinutes.upperBound), the fixed section range."

    case .pastMidnight(let name):
      "\(name) must be at most \(TimeUnits.hoursPerDay), midnight."

    case .outOfOrder(let earlier, let later):
      "\(earlier) must be less than \(later)."
    }
  }
}
