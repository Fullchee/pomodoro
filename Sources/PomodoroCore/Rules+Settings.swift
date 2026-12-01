/// The settings behind the password: every instance property of `Rules`, by name.
extension Rules {
  private struct SettingKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) {
      self.stringValue = stringValue
    }

    init?(intValue _: Int) {
      nil
    }
  }

  /// Every setting's name, sorted.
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
      "workDayStartHour": \.workDayStartHour,
      "workDayEndHour": \.workDayEndHour,
    ]
  }

  /// Decodes every setting by name; one missing from an older config.json keeps its default.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: SettingKey.self)
    self.init()
    for (name, keyPath) in Self.settingKeyPaths {
      if let value = try container.decodeIfPresent(Int.self, forKey: SettingKey(stringValue: name)) {
        self[keyPath: keyPath] = value
      }
    }
  }

  /// The value of the named setting, or nil when no setting has that name.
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

  /// Throws when a setting is below 1, out of the section range, past midnight or out of order.
  public func validate() throws(SettingsError) {
    for name in Self.settingNames where knownValue(of: name) < 1 {
      throw .notPositive(name)
    }
    for name in ["shortBreakMaxSectionMinutes", "stormOrRainCapMinutes"]
    where !Self.sectionMinutes.contains(knownValue(of: name)) {
      throw .outOfSectionRange(name)
    }
    if strongWarningMinutes >= warningMinutes {
      throw .outOfOrder(earlier: "strongWarningMinutes", later: "warningMinutes")
    }
    if countdownSeconds >= strongWarningMinutes * TimeUnits.secondsPerMinute {
      throw .outOfOrder(earlier: "countdownSeconds", later: "strongWarningMinutes")
    }
    if workDayEndHour > TimeUnits.hoursPerDay {
      throw .pastMidnight("workDayEndHour")
    }
    if workDayStartHour >= workDayEndHour {
      throw .outOfOrder(earlier: "workDayStartHour", later: "workDayEndHour")
    }
    if tamperPenaltyMinutes > tamperPenaltyCapMinutes {
      throw .outOfOrder(earlier: "tamperPenaltyMinutes", later: "tamperPenaltyCapMinutes")
    }
  }

  private func knownValue(of name: String) -> Int {
    guard let setting = value(of: name) else {
      preconditionFailure("\(name) is not a setting; only names from settingKeyPaths reach here")
    }
    return setting
  }
}
