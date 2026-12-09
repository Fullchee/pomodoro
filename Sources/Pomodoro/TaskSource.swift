import Foundation
import PomodoroCore
import Security

/// Your open Jira tickets for the break lock, re-read every 5 minutes.
///
/// The config lives in the login Keychain, read once at launch: a Keychain prompt would sit unseen behind the lock.
@MainActor
internal final class TaskSource {
  internal enum KeychainError: LocalizedError {
    case status(OSStatus)

    internal var errorDescription: String? {
      switch self {
      case .status(let status):
        "Keychain error \(status): \(SecCopyErrorMessageString(status, nil) as String? ?? "unknown")"
      }
    }
  }

  private static let service = "local.pomodoro.jira"
  private static let refreshSeconds: TimeInterval = 300

  private static var query: [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
  }

  internal private(set) var config: JiraConfig?
  internal private(set) var tickets: [JiraTicket] = []
  /// Why the last read failed, or nil after a good one.
  internal private(set) var problem: TaskSourceError?
  private let http = URLSessionHTTPClient()
  private var timer: Timer?
  private var reading = false

  private static func load() -> JiraConfig? {
    var item = query
    item[kSecReturnData] = true
    var result: CFTypeRef?
    // The Keychain writes the item's data into `result`, which this function owns for the call.
    let status = unsafe SecItemCopyMatching(item as CFDictionary, &result)
    guard status == errSecSuccess, let data = result as? Data else {
      return nil
    }
    return try? JSONDecoder().decode(JiraConfig.self, from: data)
  }

  /// Reads the saved config and re-reads the tickets now and every 5 minutes.
  internal func start() {
    config = Self.load()
    let repeating = Timer(timeInterval: Self.refreshSeconds, repeats: true) { _ in
      MainActor.assumeIsolated { self.refresh() }
    }
    RunLoop.main.add(repeating, forMode: .common)
    timer = repeating
    refresh()
  }

  /// Saves the config, or removes it when nil, then re-reads the tickets.
  internal func connect(_ config: JiraConfig?) async throws {
    SecItemDelete(Self.query as CFDictionary)
    if let config {
      var item = Self.query
      item[kSecValueData] = try JSONEncoder().encode(config)
      let status = SecItemAdd(item as CFDictionary, nil)
      guard status == errSecSuccess else {
        throw KeychainError.status(status)
      }
    }
    self.config = config
    tickets = []
    problem = nil
    await read()
  }

  private func refresh() {
    Task { await read() }
  }

  private func read() async {
    guard let config, !reading else {
      return
    }
    reading = true
    defer { reading = false }
    do {
      tickets = try await config.tickets(http: http)
      problem = nil
    } catch {
      problem = error
    }
  }

  isolated deinit {
    timer?.invalidate()
  }
}
