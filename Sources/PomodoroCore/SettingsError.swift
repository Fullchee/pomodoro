/// Why a settings change was refused.
public enum SettingsError: Error, Codable, Equatable, Sendable, CustomStringConvertible {
  case notPositive(String)
  case outOfOrder(earlier: String, later: String)
  case outOfSectionRange(String)
  case unknown(String)

  /// A message naming the setting and the rule it broke.
  public var description: String {
    switch self {
    case .unknown(let name):
      "No setting named \(name). Settings: \(Rules.settingNames.joined(separator: ", "))."

    case .notPositive(let name):
      "\(name) must be at least 1."

    case .outOfSectionRange(let name):
      "\(name) must be \(Rules.sectionMinutes.lowerBound)-\(Rules.sectionMinutes.upperBound), the fixed section range."

    case .outOfOrder(let earlier, let later):
      "\(earlier) must come before \(later), so it must be shorter."
    }
  }
}
