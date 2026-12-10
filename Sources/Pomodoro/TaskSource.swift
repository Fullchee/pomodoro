import Foundation
import PomodoroCore
import Security

/// A generic class can't hold a static stored constant.
private let kRefreshSeconds: TimeInterval = 300
/// `just install` saves a config from another process, so the running app re-reads the Keychain on this.
private let kConfigChanged = Notification.Name("local.pomodoro.taskSourceConfigChanged")

/// One service's intentions for the break lock, re-read every 5 minutes.
///
/// The config lives in the login Keychain, read once at launch: a Keychain prompt would sit unseen behind the lock.
@MainActor
internal final class TaskSource<Config: TaskSourceConfig>: PickSource {
  internal enum KeychainError: LocalizedError {
    case status(OSStatus)

    internal var errorDescription: String? {
      switch self {
      case .status(let status):
        "Keychain error \(status): \(SecCopyErrorMessageString(status, nil) as String? ?? "unknown")"
      }
    }
  }

  internal let name: String
  internal let emptyMessage: String
  internal private(set) var config: Config?
  internal private(set) var intentions: [String] = []
  internal private(set) var problem: TaskSourceError?
  private let keychainService: String
  private let http = URLSessionHTTPClient()
  private var timer: Timer?
  private var reading = false
  private var observer: (any NSObjectProtocol)?

  internal var isConnected: Bool { config != nil }

  private var query: [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: keychainService]
  }

  /// `keychainService` names the Keychain item that holds the config.
  internal init(name: String, keychainService: String, emptyMessage: String) {
    self.name = name
    self.keychainService = keychainService
    self.emptyMessage = emptyMessage
  }

  /// Reads the saved config and re-reads the list now and every 5 minutes.
  internal func start() {
    config = load()
    observer = DistributedNotificationCenter.default().addObserver(
      forName: kConfigChanged, object: nil, queue: .main
    ) { _ in
      MainActor.assumeIsolated { self.reload() }
    }
    let repeating = Timer(timeInterval: kRefreshSeconds, repeats: true) { _ in
      MainActor.assumeIsolated { self.refresh() }
    }
    RunLoop.main.add(repeating, forMode: .common)
    timer = repeating
    refresh()
  }

  /// Saves the config, or removes it when nil, then re-reads the list.
  internal func connect(_ config: Config?) async throws {
    SecItemDelete(query as CFDictionary)
    if let config {
      var item = query
      item[kSecValueData] = try JSONEncoder().encode(config)
      let status = SecItemAdd(item as CFDictionary, nil)
      guard status == errSecSuccess else {
        throw KeychainError.status(status)
      }
    }
    self.config = config
    intentions = []
    problem = nil
    await read()
  }

  /// Validates and saves the config, then says how many items it found or why it failed.
  internal func connectReport(_ config: Config) async -> (message: String, isConnected: Bool) {
    do {
      try config.validate()
      try await connect(config)
    } catch {
      return ("\(error)", false)
    }
    if let problem {
      return (problem.description, false)
    }
    return ("Connected: \(intentions.count) to pick from", true)
  }

  /// Saves the JSON config `just install` pipes in, prints the result and tells the running app to reload.
  internal func connectFromStandardInput() async -> Bool {
    let report: (message: String, isConnected: Bool)
    do {
      let piped = try JSONDecoder().decode(Config.self, from: FileHandle.standardInput.readDataToEndOfFile())
      report = await connectReport(piped)
    } catch {
      report = ("Pomodoro can't read the config: \(error)", false)
    }
    print(report.message)
    DistributedNotificationCenter.default().postNotificationName(
      kConfigChanged, object: nil, userInfo: nil, deliverImmediately: true
    )
    return report.isConnected
  }

  private func reload() {
    config = load()
    intentions = []
    problem = nil
    refresh()
  }

  private func load() -> Config? {
    var item = query
    item[kSecReturnData] = true
    var result: CFTypeRef?
    // The Keychain writes the item's data into `result`, which this function owns for the call.
    let status = unsafe SecItemCopyMatching(item as CFDictionary, &result)
    guard status == errSecSuccess, let data = result as? Data else {
      return nil
    }
    return try? JSONDecoder().decode(Config.self, from: data)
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
      intentions = try await config.intentions(http: http)
      problem = nil
    } catch {
      problem = error
    }
  }

  isolated deinit {
    timer?.invalidate()
    if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
  }
}

extension TaskSource where Config == JiraConfig {
  internal static func jira() -> TaskSource<JiraConfig> {
    TaskSource(name: "Jira", keychainService: "local.pomodoro.jira", emptyMessage: "No open tickets")
  }
}

extension TaskSource where Config == TodoistConfig {
  internal static func todoist() -> TaskSource<TodoistConfig> {
    TaskSource(name: "Todoist", keychainService: "local.pomodoro.todoist", emptyMessage: "Nothing due today")
  }
}

extension TaskSource: SearchablePickSource where Config == JiraConfig {
  internal func search(_ text: String) async throws(TaskSourceError) -> [String] {
    guard let config else {
      return []
    }
    return try await config.search(text, http: http)
  }
}
