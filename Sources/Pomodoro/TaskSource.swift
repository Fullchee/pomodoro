import Foundation
import PomodoroCore

/// A generic class can't hold a static stored constant.
private let kRefreshSeconds: TimeInterval = 300
/// Waits for a pause in typing, so each keystroke doesn't send a Jira request.
private let kTypingWaitMilliseconds = 300
/// `just install` saves a config from another process, so the running app reloads its config on this.
private let kConfigChanged = Notification.Name("local.pomodoro.taskSourceConfigChanged")

/// One service's intentions for the break lock: its list, re-read every 5 minutes, and the current search.
///
/// The saved config is read at launch, not at the lock: a Keychain prompt would sit unseen behind the lock.
@MainActor
internal final class TaskSource<Config: TaskSourceConfig>: PickSource {
  internal let name: String
  internal private(set) var config: Config?
  internal var onChange: () -> Void = {
    // Changes before the lock sets a handler show when it first draws.
  }
  private let emptyMessage: String
  private let store: any TaskSourceConfigStore
  private let http: any HTTPClient
  private let typingWait: Duration
  private var list: Result<[String], TaskSourceError> = .success([])
  private var query = ""
  /// The answer to `query`, or nil while it is on its way.
  private var found: Result<[String], TaskSourceError>?
  /// Cancelled when the query or config changes, so only an uncancelled search's answer counts.
  private var searching: Task<Void, Never>?
  private var timer: Timer?
  /// Counts the configs this source has held, so an answer can tell whether its config was replaced.
  private var configNumber = 0
  private var readingConfigNumber: Int?
  private var observer: (any NSObjectProtocol)?

  internal var canSearch: Bool { config is any SearchableTaskSourceConfig }

  internal var lines: PickLines {
    guard config != nil else {
      return .message("Not connected yet. The menu bar has Connect \(name)…")
    }
    switch query.isEmpty ? list : found {
    case nil:
      return .message("Searching…")

    case .failure(let problem):
      return .message(problem.description)

    case .success(let picks) where picks.isEmpty:
      return .message(query.isEmpty ? emptyMessage : "No matches")

    case .success(let picks):
      return .picks(picks)
    }
  }

  internal init(
    name: String,
    emptyMessage: String,
    store: any TaskSourceConfigStore,
    http: any HTTPClient,
    typingWait: Duration
  ) {
    self.name = name
    self.emptyMessage = emptyMessage
    self.store = store
    self.http = http
    self.typingWait = typingWait
  }

  /// Reads the saved config and re-reads the list now and every 5 minutes.
  internal func start() {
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
    reload()
  }

  /// Saves the config, or removes it when nil, then re-reads the list.
  ///
  /// Returns this config's own answer, even when another connect replaced it meanwhile.
  @discardableResult
  internal func connect(_ config: Config?) async throws -> Result<[String], TaskSourceError> {
    try store.save(config.map { try JSONEncoder().encode($0) })
    replaceConfig(with: config)
    guard let config else {
      return .success([])
    }
    return await read(config)
  }

  /// Validates and saves the config, then says how many items it found or why it failed.
  internal func connectReport(_ config: Config) async -> (message: String, isConnected: Bool) {
    do {
      try config.validate()
      let picks = try await connect(config).get()
      return ("Connected: \(picks.count) to pick from", true)
    } catch {
      return ("\(error)", false)
    }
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

  /// Reads the saved config again after another process changed it, then re-reads the list.
  internal func reload() {
    replaceConfig(with: store.load().flatMap { try? JSONDecoder().decode(Config.self, from: $0) })
    refresh()
  }

  private func replaceConfig(with config: Config?) {
    self.config = config
    configNumber += 1
    list = .success([])
    askQuery(after: .zero)
    onChange()
  }

  internal func search(_ text: String) {
    query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    askQuery(after: typingWait)
    onChange()
  }

  /// Drops the last search and asks the current config for the current query.
  private func askQuery(after wait: Duration) {
    searching?.cancel()
    found = nil
    guard let service = config as? any SearchableTaskSourceConfig, !query.isEmpty else {
      return
    }
    let asked = query
    searching = Task {
      try? await Task.sleep(for: wait)
      guard !Task.isCancelled else {
        return
      }
      let answer: Result<[String], TaskSourceError>
      do throws(TaskSourceError) {
        answer = .success(try await service.search(asked, http: http))
      } catch {
        answer = .failure(error)
      }
      guard !Task.isCancelled else {
        return
      }
      found = answer
      onChange()
    }
  }

  private func refresh() {
    Task {
      guard let config, readingConfigNumber != configNumber else {
        return
      }
      await read(config)
    }
  }

  @discardableResult
  private func read(_ config: Config) async -> Result<[String], TaskSourceError> {
    let number = configNumber
    readingConfigNumber = number
    let answer: Result<[String], TaskSourceError>
    do {
      answer = .success(try await config.intentions(http: http))
    } catch {
      answer = .failure(error)
    }
    guard number == configNumber else {
      return answer
    }
    readingConfigNumber = nil
    list = answer
    onChange()
    return answer
  }

  isolated deinit {
    timer?.invalidate()
    if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
  }
}

extension TaskSource where Config == JiraConfig {
  internal static func jira() -> TaskSource<JiraConfig> {
    TaskSource(
      name: "Jira",
      emptyMessage: "No open tickets",
      store: KeychainConfigStore(service: "local.pomodoro.jira"),
      http: URLSessionHTTPClient(),
      typingWait: .milliseconds(kTypingWaitMilliseconds)
    )
  }
}

extension TaskSource where Config == TodoistConfig {
  internal static func todoist() -> TaskSource<TodoistConfig> {
    TaskSource(
      name: "Todoist",
      emptyMessage: "Nothing due today",
      store: KeychainConfigStore(service: "local.pomodoro.todoist"),
      http: URLSessionHTTPClient(),
      typingWait: .milliseconds(kTypingWaitMilliseconds)
    )
  }
}
