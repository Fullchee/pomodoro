import Foundation

extension DaemonService {
  internal static func openTamperLog(
    store: FileDaemonStore,
    log: @Sendable (DaemonLogEntry) -> Void
  ) -> TamperLog? {
    do {
      return try TamperLog(url: store.directory.appending(path: TamperLog.fileName))
    } catch {
      log(.storeFailed("tamper log unavailable: \(error)"))
      return nil
    }
  }

  /// The saved config, or the defaults with `readable` false when the file can't be read.
  internal static func loadConfig(
    store: FileDaemonStore,
    log: @Sendable (DaemonLogEntry) -> Void
  ) -> (config: DaemonConfig, readable: Bool) {
    do {
      return (try store.loadConfig() ?? DaemonConfig(), true)
    } catch {
      log(.storeFailed("config unreadable, using defaults: \(error)"))
      return (DaemonConfig(), false)
    }
  }

  /// Restores this boot's timeline into `state`; returns an earlier boot's timeline instead of restoring it.
  internal static func restoreTimeline(
    into state: inout State,
    store: FileDaemonStore,
    bootSession: String,
    log: @Sendable (DaemonLogEntry) -> Void
  ) -> SavedTimeline? {
    do {
      guard let saved = try store.loadTimeline() else {
        return nil
      }
      guard saved.bootSession == bootSession else {
        // Monotonic instants reset at boot; the used Meeting hold is a Toronto Day, so a reboot keeps it.
        state.timeline = Timeline(rules: state.config.rules, meetingHoldDay: saved.timeline.meetingHoldDay)
        return saved
      }
      state.timeline = saved.timeline
      // Sleep while the daemon was down still counts, so catch-up starts from the saved total.
      state.lastTotalSleep = .nanoseconds(saved.totalSleepNanoseconds)
    } catch {
      log(.storeFailed("timeline unreadable, starting idle: \(error)"))
    }
    return nil
  }
}
