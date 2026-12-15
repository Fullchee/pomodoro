import Foundation

extension DaemonService {
  /// How the settings password guards one settings request.
  private enum PasswordGuard {
    case open
    case required(password: String)
    /// With no password set yet there is no holder to ask.
    case waivedUntilSet(password: String)
  }

  /// Every third wrong password in a row counts as one tamper event.
  private static let wrongPasswordsPerTamper = 3

  /// The only way into the settings: checks the request's password guard, then applies its change.
  internal func answerSettings(_ request: DaemonRequest, in state: inout State) -> DaemonResponse {
    let (passwordGuard, change) = settingsChange(for: request)
    if let refusal = refusal(by: passwordGuard, in: &state) {
      return .failure(refusal)
    }
    return change(&state)
  }

  private func settingsChange(
    for request: DaemonRequest
  ) -> (PasswordGuard, (inout State) -> DaemonResponse) {
    switch request {
    case .settings:
      (.open, { .settings($0.config.rules, meetingPatterns: $0.config.meetingPatterns) })

    case .changeSetting(let name, let value, let password):
      (.required(password: password), { self.changeSetting(name, to: value, in: &$0) })

    case .setPassword(let current, let new):
      (.waivedUntilSet(password: current ?? ""), { self.setPassword(new, in: &$0) })

    case .setAlerts(let alerts, let password):
      (.required(password: password), { self.setAlerts(alerts, in: &$0) })

    case .authorizeUninstall(let password):
      (.waivedUntilSet(password: password), { self.authorizeUninstall(in: &$0) })

    case .setJournal(let journal, let password):
      (.waivedUntilSet(password: password), { self.setJournal(journal, in: &$0) })

    case .setMeetingPatterns(let patterns, let password):
      (.required(password: password), { self.setMeetingPatterns(patterns, in: &$0) })

    default:
      preconditionFailure("answer(_:in:) sends only settings requests here")
    }
  }

  /// A lost config refuses every guarded request: its password hash can't be trusted.
  private func refusal(by passwordGuard: PasswordGuard, in state: inout State) -> DaemonError? {
    switch passwordGuard {
    case .open:
      nil

    case _ where state.configLost:
      .configLost

    case .required(let password):
      checkPassword(password, in: &state)

    case .waivedUntilSet(let password):
      state.config.password == nil ? nil : checkPassword(password, in: &state)
    }
  }

  /// nil turns sync off.
  ///
  /// Queued uploads stay for when it's back on.
  private func setJournal(_ journal: JournalConfig?, in state: inout State) -> DaemonResponse {
    do {
      try journal?.validate()
    } catch {
      return .failure(error)
    }
    state.config.journal = journal
    state.journalPass.retryNow()
    saveConfig(state.config)
    log(.journalSet)
    return .ok
  }

  /// Trimmed, so a stray space can't make a pattern that never matches.
  private func setMeetingPatterns(_ patterns: [String], in state: inout State) -> DaemonResponse {
    let trimmed = patterns.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    if trimmed.contains(where: \.isEmpty) {
      return .failure(.emptyMeetingPattern)
    }
    state.config.meetingPatterns = trimmed
    saveConfig(state.config)
    log(.meetingPatternsSet(trimmed))
    return .settings(state.config.rules, meetingPatterns: trimmed)
  }

  private func changeSetting(_ name: String, to value: Int, in state: inout State) -> DaemonResponse {
    do {
      state.config.rules = try state.config.rules.setting(name, to: value)
    } catch {
      return .failure(.invalidSetting(error))
    }
    saveConfig(state.config)
    log(.settingChanged(name: name, value: value))
    return .settings(state.config.rules, meetingPatterns: state.config.meetingPatterns)
  }

  private func setPassword(_ new: String, in state: inout State) -> DaemonResponse {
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
  private func setAlerts(_ alerts: AlertConfig, in state: inout State) -> DaemonResponse {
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

  /// The holder hears of it, so the missed pings that follow aren't a surprise.
  private func authorizeUninstall(in state: inout State) -> DaemonResponse {
    if case .onBreak = state.timeline.state {
      return .failure(.onBreak)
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
