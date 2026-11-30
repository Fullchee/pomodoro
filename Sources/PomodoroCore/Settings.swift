/// The settings behind the password: every instance property of `Rules`, by name.
extension Rules {
  public static var settingNames: [String] {
    settingKeyPaths.keys.sorted()
  }

  private static var settingKeyPaths: [String: WritableKeyPath<Rules, Int>] {
    [
      "shortBreakMinutes": \.shortBreakMinutes,
      "longBreakMinutes": \.longBreakMinutes,
      "shortBreakMaxSectionMinutes": \.shortBreakMaxSectionMinutes,
      "warningMinutes": \.warningMinutes,
      "strongWarningMinutes": \.strongWarningMinutes,
      "countdownSeconds": \.countdownSeconds,
      "callDelayCapMinutes": \.callDelayCapMinutes,
      "checkInIntervalHours": \.checkInIntervalHours,
      "stormOrRainCapMinutes": \.stormOrRainCapMinutes,
      "tamperPenaltyMinutes": \.tamperPenaltyMinutes,
      "tamperPenaltyCapMinutes": \.tamperPenaltyCapMinutes,
      "calendarGapMinutes": \.calendarGapMinutes,
    ]
  }

  public func value(of name: String) -> Int? {
    Self.settingKeyPaths[name].map { self[keyPath: $0] }
  }

  /// A copy with one setting changed, refused when the result breaks a rule.
  public func setting(_ name: String, to value: Int) throws(SettingsError) -> Rules {
    guard let keyPath = Self.settingKeyPaths[name] else { throw .unknown(name) }
    var changed = self
    changed[keyPath: keyPath] = value
    try changed.validate()
    return changed
  }

  public func validate() throws(SettingsError) {
    for name in Self.settingNames where value(of: name)! < 1 {
      throw .notPositive(name)
    }
    for name in ["shortBreakMaxSectionMinutes", "stormOrRainCapMinutes"]
    where !Rules.sectionMinutes.contains(value(of: name)!) {
      throw .outOfSectionRange(name)
    }
    if strongWarningMinutes >= warningMinutes {
      throw .outOfOrder(earlier: "strongWarningMinutes", later: "warningMinutes")
    }
    if countdownSeconds >= 60 * strongWarningMinutes {
      throw .outOfOrder(earlier: "countdownSeconds", later: "strongWarningMinutes")
    }
    if tamperPenaltyMinutes > tamperPenaltyCapMinutes {
      throw .outOfOrder(earlier: "tamperPenaltyMinutes", later: "tamperPenaltyCapMinutes")
    }
  }
}

public enum SettingsError: Error, Codable, Equatable, Sendable, CustomStringConvertible {
  case unknown(String)
  case notPositive(String)
  case outOfSectionRange(String)
  case outOfOrder(earlier: String, later: String)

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
