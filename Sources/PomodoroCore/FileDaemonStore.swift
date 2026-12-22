internal import Foundation

/// Restores and saves the daemon's state in one folder, in files readable only by root.
///
/// A failed read or write is logged, never thrown: the timer keeps running without its files.
internal struct FileDaemonStore: Sendable {
  /// The contents of timeline.json.
  ///
  /// Monotonic instants reset at boot, so the timeline only restores within the boot that saved it.
  private struct SavedTimeline: Codable {
    var bootSession: String
    var totalSleepNanoseconds: Int64
    var timeline: Timeline
  }

  private let directory: URL
  private let bootSession: String
  private let log: @Sendable (DaemonLogEntry) -> Void

  private var configURL: URL { directory.appending(path: "config.json") }
  private var timelineURL: URL { directory.appending(path: "timeline.json") }
  private var journalURL: URL { directory.appending(path: "journal.json") }
  /// Written once the holder sets a password, so losing config.json can't pass for a fresh install.
  private var passwordMarkerURL: URL { directory.appending(path: "password-set") }

  private var passwordWasSet: Bool { FileManager.default.fileExists(atPath: passwordMarkerURL.path) }

  internal init(directory: URL, bootSession: String, log: @escaping @Sendable (DaemonLogEntry) -> Void) {
    self.directory = directory
    self.bootSession = bootSession
    self.log = log
  }

  /// The saved state, with defaults for whatever is missing or unreadable.
  ///
  /// `clockSleep` is the clock's sleep total now, for when this boot has no saved timeline.
  internal func restore(clockSleep: Duration) -> SavedState {
    var state = SavedState(totalSleep: clockSleep)
    restoreConfig(into: &state)
    do {
      state.journal = try load(journalURL) ?? state.journal
    } catch {
      log(.storeFailed("journal queue unreadable, starting empty: \(error)"))
    }
    restoreTimeline(into: &state)
    return state
  }

  /// Writes what changed between the two states.
  internal func save(from before: SavedState, to after: SavedState) {
    // A restart replays sleep since the saved total, so an unsaved sleep would join the next one.
    let slept = after.totalSleep - before.totalSleep >= MacReading.minimumSleep
    if after.timeline != before.timeline || after.earlierBoot != before.earlierBoot || slept {
      let saved = SavedTimeline(
        bootSession: bootSession,
        totalSleepNanoseconds: after.totalSleep.nanoseconds,
        timeline: after.timeline
      )
      write(saved, to: timelineURL, name: "timeline")
    }
    if after.config != before.config {
      write(after.config, to: configURL, name: "config")
    }
    // After the config: a marker with no saved password means a lost config, which locks every setting.
    if after.config.password != nil, after.config.password != before.config.password {
      markPasswordSet()
    }
    if after.journal != before.journal {
      write(after.journal, to: journalURL, name: "journal queue")
    }
  }

  private func restoreConfig(into state: inout SavedState) {
    do {
      state.config = try load(configURL) ?? state.config
      state.configLost = passwordWasSet && state.config.password == nil
    } catch {
      log(.storeFailed("config unreadable, using defaults: \(error)"))
      state.configLost = true
    }
    // Installs from before the marker existed, or whose marker write failed, get it now.
    if state.config.password != nil, !passwordWasSet {
      markPasswordSet()
    }
  }

  private func restoreTimeline(into state: inout SavedState) {
    state.timeline = Timeline(rules: state.config.rules)
    do {
      guard let saved: SavedTimeline = try load(timelineURL) else {
        return
      }
      if saved.bootSession == bootSession {
        state.timeline = saved.timeline
        // Sleep while the daemon was down still counts, so catch-up starts from the saved total.
        state.totalSleep = .nanoseconds(saved.totalSleepNanoseconds)
      } else {
        // The used Meeting hold is a Toronto Day, not a monotonic instant, so a reboot keeps it.
        state.timeline = Timeline(rules: state.config.rules, meetingHoldDay: saved.timeline.meetingHoldDay)
        state.earlierBoot = saved.timeline
      }
    } catch {
      log(.storeFailed("timeline unreadable, starting idle: \(error)"))
    }
  }

  private func markPasswordSet() {
    write(true, to: passwordMarkerURL, name: "password marker")
  }

  private func load<Value: Decodable>(_ url: URL) throws -> Value? {
    guard FileManager.default.fileExists(atPath: url.path) else {
      return nil
    }
    return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
  }

  private func write(_ value: some Encodable, to url: URL, name: String) {
    do {
      try JSONEncoder().encode(value).write(to: url, options: .atomic)
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    } catch {
      log(.storeFailed("\(name) not saved: \(error)"))
    }
  }
}
