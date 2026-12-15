import Foundation

extension DaemonService {
  /// Every third wrong password in a row counts as one tamper event.
  private static let wrongPasswordsPerTamper = 3

  /// nil turns sync off.
  ///
  /// Queued uploads stay for when it's back on. With no password set yet there is no holder to ask, like uninstall.
  internal func setJournal(_ journal: JournalConfig?, password: String, in state: inout State) -> DaemonResponse {
    if state.config.password != nil, let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    do {
      try journal?.validate()
    } catch {
      return .failure(error)
    }
    state.config.journal = journal
    state.journalRetryAt = nil
    state.busyCheckedAt = nil
    saveConfig(state.config)
    log(.journalSet)
    return .ok
  }

  /// Trimmed, so a stray space can't make a pattern that never matches.
  internal func setMeetingPatterns(_ patterns: [String], password: String, in state: inout State) -> DaemonResponse {
    if let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    let trimmed = patterns.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    if trimmed.contains(where: \.isEmpty) {
      return .failure(.emptyMeetingPattern)
    }
    state.config.meetingPatterns = trimmed
    saveConfig(state.config)
    log(.meetingPatternsSet(trimmed))
    return settings(state.config)
  }

  /// Trimmed, so a stray space can't name an account that never matches.
  internal func setBusyAccounts(_ accounts: [String], password: String, in state: inout State) -> DaemonResponse {
    if let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    let trimmed = accounts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    if trimmed.contains(where: \.isEmpty) {
      return .failure(.emptyBusyAccount)
    }
    state.config.busyAccounts = trimmed
    saveConfig(state.config)
    log(.busyAccountsSet(trimmed))
    return settings(state.config)
  }

  internal func settings(_ config: DaemonConfig) -> DaemonResponse {
    .settings(config.rules, meetingPatterns: config.meetingPatterns, busyAccounts: config.busyAccounts)
  }

  internal func changeSetting(
    _ name: String, to value: Int, password: String, in state: inout State
  ) -> DaemonResponse {
    if let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    do {
      state.config.rules = try state.config.rules.setting(name, to: value)
    } catch {
      return .failure(.invalidSetting(error))
    }
    saveConfig(state.config)
    log(.settingChanged(name: name, value: value))
    return settings(state.config)
  }

  internal func setPassword(current: String?, new: String, in state: inout State) -> DaemonResponse {
    if state.config.password != nil, let refusal = checkPassword(current ?? "", in: &state) {
      return .failure(refusal)
    }
    guard !new.isEmpty else {
      return .failure(.emptyPassword)
    }
    state.config.password = PasswordHash(password: new, iterations: passwordIterations)
    saveConfig(state.config)
    markPasswordSet()
    log(.passwordSet)
    return .ok
  }

  /// Sends a test push right away, so the holder sees alerts work.
  internal func setAlerts(_ alerts: AlertConfig, password: String, in state: inout State) -> DaemonResponse {
    if let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    do {
      try alerts.validate()
    } catch {
      return .failure(error)
    }
    state.config.alerts = alerts
    saveConfig(state.config)
    log(.alertsSet)
    state.outbox.append(.push(title: "Pomodoro alerts on", message: "Tamper alerts for this Mac now come here."))
    return .ok
  }

  /// With no password set yet there is no holder to ask, so uninstall is allowed.
  ///
  /// The holder hears of it, so the missed pings that follow aren't a surprise.
  internal func authorizeUninstall(password: String, in state: inout State) -> DaemonResponse {
    if case .onBreak = state.timeline.state {
      return .failure(.onBreak)
    }
    if state.config.password != nil, let refusal = checkPassword(password, in: &state) {
      return .failure(refusal)
    }
    log(.uninstallAuthorized)
    state.outbox.append(
      .push(title: "Pomodoro uninstall", message: "Uninstall was authorized with the settings password.")
    )
    return .ok
  }

  /// nil when the password matches.
  ///
  /// Every third wrong guess in a row is trigger 8.
  private func checkPassword(_ password: String, in state: inout State) -> DaemonError? {
    guard let hash = state.config.password else {
      return .passwordNotSet
    }
    if hash.matches(password) {
      state.wrongPasswords = 0
      return nil
    }
    state.wrongPasswords += 1
    if state.wrongPasswords.isMultiple(of: Self.wrongPasswordsPerTamper) {
      tamper(.wrongPassword(times: state.wrongPasswords), in: &state)
    }
    return .wrongPassword
  }

  internal func markPasswordSet() {
    do {
      try store.markPasswordSet()
    } catch {
      log(.storeFailed("password marker not saved: \(error)"))
    }
  }

  private func saveConfig(_ config: DaemonConfig) {
    do {
      try store.save(config)
    } catch {
      log(.storeFailed("config not saved: \(error)"))
    }
  }
}
