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
    TaskSource(name: "Todoist", emptyMessage: "Nothing due today", store: store, http: http)
  }

  private func waitForIntentions(_ source: TaskSource<TodoistConfig>) async throws {
    while source.intentions.isEmpty { try await Task.sleep(for: .milliseconds(1)) }
  }

  @Test
  internal func startingListsTheSavedConfigsIntentions() async throws {
    store.saved = try JSONEncoder().encode(Self.old)
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    source.start()
    try await waitForIntentions(source)
    #expect(source.config == Self.old)
    #expect(source.intentions == ["Old task"])
  }

  @Test
  internal func connectingSavesTheConfigAndReportsTheCount() async throws {
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    let report = await source.connectReport(Self.new)
    #expect(report.message == "Connected: 1 to pick from")
    #expect(report.isConnected)
    #expect(source.intentions == ["New task"])
    let saved = try #require(store.saved)
    #expect(try JSONDecoder().decode(TodoistConfig.self, from: saved) == Self.new)
  }

  @Test
  internal func aRefusedTokenReportsWhy() async {
    let source = source(TodoistHTTP(tasks: [:], held: []))
    let report = await source.connectReport(Self.new)
    #expect(report.message == "The token was refused. Connect again from the menu bar.")
    #expect(!report.isConnected)
    #expect(source.problem == .refused(status: 401))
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
    #expect(source.intentions == ["Old task"])
  }

  @Test
  internal func disconnectingRemovesTheConfigAndTheList() async throws {
    let source = source(TodoistHTTP(tasks: Self.tasks, held: []))
    try await source.connect(Self.old)
    try await source.connect(nil)
    #expect(store.saved == nil)
    #expect(!source.isConnected)
    #expect(source.intentions.isEmpty)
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
    #expect(source.intentions == ["New task"])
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
    #expect(source.problem == nil)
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
    try await waitForIntentions(source)
    #expect(source.intentions == ["New task"])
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
    #expect(source.intentions.isEmpty)
  }
}
