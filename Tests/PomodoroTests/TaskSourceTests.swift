import Foundation
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite(.timeLimit(.minutes(1)))
internal struct TaskSourceTests {
  private static let old = TodoistConfig(token: "old")
  private static let new = TodoistConfig(token: "new")
  private static let tasks = ["old": "Old task", "new": "New task"]

  private let store = MemoryConfigStore()

  private func source(_ http: TodoistHTTP) -> TaskSource<TodoistConfig> {
    TaskSource(name: "Todoist", emptyMessage: "Nothing due today", store: store, http: http, typingWait: .zero)
  }

  private func wait(for task: String, in source: TaskSource<TodoistConfig>) async throws {
    while source.lines != .picks([task]) { try await Task.sleep(for: .milliseconds(1)) }
  }

  @Test
  internal func startingListsTheSavedConfigsIntentions() async throws {
    store.saved = try JSONEncoder().encode(Self.old)
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    source.start()
    try await wait(for: "Old task", in: source)
    #expect(source.config == Self.old)
  }

  @Test
  internal func connectingSavesTheConfigAndReportsTheCount() async throws {
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    let report = await source.connectReport(Self.new)
    #expect(report.message == "Connected: 1 to pick from")
    #expect(report.isConnected)
    #expect(source.lines == .picks(["New task"]))
    let saved = try #require(store.saved)
    #expect(try JSONDecoder().decode(TodoistConfig.self, from: saved) == Self.new)
  }

  @Test
  internal func aRefusedTokenReportsWhy() async {
    let source = source(TodoistHTTP(tasks: [:], held: []))
    let report = await source.connectReport(Self.new)
    #expect(report.message == "The token was refused. Connect again from the menu bar.")
    #expect(!report.isConnected)
    #expect(source.lines == .message("The token was refused. Connect again from the menu bar."))
  }

  @Test
  internal func anEmptyListSaysSo() async throws {
    let source = TaskSource<JiraConfig>(
      name: "Jira",
      emptyMessage: "No open tickets",
      store: store,
      http: JiraHTTP(tickets: ["old list": []], held: []),
      typingWait: .zero
    )
    let site = try #require(URL(string: "https://old"))
    try await source.connect(JiraConfig(site: site, email: "me@example.com", token: "token"))
    #expect(source.lines == .message("No open tickets"))
  }

  @Test
  internal func onlyAServiceWithASearchCanSearch() async {
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    _ = await source.connectReport(Self.old)
    #expect(!source.canSearch)
  }

  @Test
  internal func aConfigThatCannotBeSavedReportsWhyAndKeepsTheOldOne() async {
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    _ = await source.connectReport(Self.old)
    store.isFull = true
    let report = await source.connectReport(Self.new)
    #expect(report.message == "The store is full")
    #expect(!report.isConnected)
    #expect(source.config == Self.old)
    #expect(source.lines == .picks(["Old task"]))
  }

  @Test
  internal func disconnectingRemovesTheConfigAndTheList() async throws {
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    try await source.connect(Self.old)
    try await source.connect(nil)
    #expect(store.saved == nil)
    #expect(source.lines == .message("Not connected yet. The menu bar has Connect Todoist…"))
  }

  @Test
  internal func connectingDuringASlowReadListsTheNewConfig() async throws {
    let http = TodoistHTTP(tasks: Self.tasks, held: ["old"])
    let source = source(http)
    let slow = Task { await source.connectReport(Self.old) }
    try await http.waitUntilAsked("old")
    let report = await source.connectReport(Self.new)
    #expect(report.message == "Connected: 1 to pick from")
    await http.release("old")
    _ = await slow.value
    #expect(source.lines == .picks(["New task"]))
  }

  @Test
  internal func aReplacedConnectReportsItsOwnAnswer() async throws {
    let http = TodoistHTTP(tasks: ["new": "New task"], held: ["old"])
    let source = source(http)
    let slow = Task { await source.connectReport(Self.old) }
    try await http.waitUntilAsked("old")
    _ = await source.connectReport(Self.new)
    await http.release("old")
    #expect(await slow.value.message == "The token was refused. Connect again from the menu bar.")
    #expect(source.lines == .picks(["New task"]))
  }

  @Test
  internal func reloadingDuringASlowReadListsTheSavedConfig() async throws {
    let http = TodoistHTTP(tasks: Self.tasks, held: ["old"])
    let source = source(http)
    let slow = Task { await source.connectReport(Self.old) }
    try await http.waitUntilAsked("old")
    store.saved = try JSONEncoder().encode(Self.new)
    source.reload()
    try await http.waitUntilAsked("new")
    await http.release("old")
    _ = await slow.value
    try await wait(for: "New task", in: source)
  }

  @Test
  internal func disconnectingDuringASlowReadKeepsTheListEmpty() async throws {
    let http = TodoistHTTP(tasks: Self.tasks, held: ["old"])
    let source = source(http)
    let slow = Task { await source.connectReport(Self.old) }
    try await http.waitUntilAsked("old")
    try await source.connect(nil)
    await http.release("old")
    _ = await slow.value
    #expect(source.lines == .message("Not connected yet. The menu bar has Connect Todoist…"))
  }
}
