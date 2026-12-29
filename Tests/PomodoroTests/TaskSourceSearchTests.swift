import Foundation
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite(.timeLimit(.minutes(1)))
internal struct TaskSourceSearchTests {
  private static let old = config("old")
  private static let new = config("new")
  private static let tickets = [
    "old list": ["Old list"], "old login": ["Old login"], "old bank": ["Old bank"], "old nothing": [],
    "new list": ["New list"], "new login": ["New login"],
  ]

  private static func config(_ host: String) -> JiraConfig {
    guard let site = URL(string: "https://\(host)") else {
      preconditionFailure("a plain host always makes a URL")
    }
    return JiraConfig(site: site, email: "me@example.com", token: "token")
  }

  private func connected(_ http: JiraHTTP, typingWait: Duration = .zero) async throws -> TaskSource<JiraConfig> {
    let source = TaskSource<JiraConfig>(
      name: "Jira", emptyMessage: "No open tickets", store: MemoryConfigStore(), http: http, typingWait: typingWait
    )
    try await source.connect(Self.old)
    return source
  }

  private func waitForAnswer(_ source: TaskSource<JiraConfig>) async throws {
    while source.lines == .message("Searching…") { try await Task.sleep(for: .milliseconds(1)) }
  }

  @Test
  internal func aSearchShowsItsMatchesInPlaceOfTheListUntilItIsCleared() async throws {
    let source = try await connected(JiraHTTP(tickets: Self.tickets, held: []))
    source.search(" login ")
    try await waitForAnswer(source)
    #expect(source.lines == .picks(["DEV-1 Old login"]))
    #expect(source.lines.topMatch == "DEV-1 Old login")
    source.search("")
    #expect(source.lines == .picks(["DEV-1 Old list"]))
  }

  @Test(arguments: [("nothing", "No matches"), ("unknown", "The service answered with HTTP 503.")])
  internal func aSearchWithoutMatchesSaysWhy(query: String, message: String) async throws {
    let source = try await connected(JiraHTTP(tickets: Self.tickets, held: []))
    source.search(query)
    try await waitForAnswer(source)
    #expect(source.lines == .message(message))
  }

  @Test
  internal func thereIsNoTopMatchDuringTheTypingWait() async throws {
    let http = JiraHTTP(tickets: Self.tickets, held: [])
    let source = try await connected(http, typingWait: .seconds(3_600))
    source.search("login")
    #expect(source.lines == .message("Searching…"))
    #expect(source.lines.topMatch == nil)
    #expect(await http.asked == ["old list"])
  }

  @Test
  internal func aQueryReplacedBeforeItIsAskedIsNeverSent() async throws {
    let http = JiraHTTP(tickets: Self.tickets, held: [])
    let source = try await connected(http)
    source.search("login")
    source.search("bank")
    try await waitForAnswer(source)
    #expect(await http.asked == ["old list", "old bank"])
  }

  @Test
  internal func aLateAnswerToAReplacedQueryIsDropped() async throws {
    let http = JiraHTTP(tickets: Self.tickets, held: ["old login"])
    let source = try await connected(http)
    source.search("login")
    try await http.waitUntilAsked("old login")
    source.search("bank")
    try await waitForAnswer(source)
    try await expectNoChange(in: source) { await http.release("old login") }
    #expect(source.lines == .picks(["DEV-1 Old bank"]))
  }

  @Test
  internal func aConfigReplacedMidSearchAsksTheNewOneAndDropsTheOldAnswer() async throws {
    let http = JiraHTTP(tickets: Self.tickets, held: ["old login"])
    let source = try await connected(http)
    source.search("login")
    try await http.waitUntilAsked("old login")
    try await source.connect(Self.new)
    try await waitForAnswer(source)
    try await expectNoChange(in: source) { await http.release("old login") }
    #expect(source.lines == .picks(["DEV-1 New login"]))
  }

  @Test
  internal func aFinishedSearchIsAskedAgainWhenItsConfigIsReplaced() async throws {
    let http = JiraHTTP(tickets: Self.tickets, held: ["new login"])
    let source = try await connected(http)
    source.search("login")
    try await waitForAnswer(source)
    try await source.connect(Self.new)
    #expect(source.lines == .message("Searching…"))
    await http.release("new login")
    try await waitForAnswer(source)
    #expect(source.lines == .picks(["DEV-1 New login"]))
  }

  @Test
  internal func disconnectingEndsTheSearch() async throws {
    let source = try await connected(JiraHTTP(tickets: Self.tickets, held: []))
    #expect(source.canSearch)
    source.search("login")
    try await source.connect(nil)
    #expect(source.lines == .message("Not connected yet. The menu bar has Connect Jira…"))
    #expect(!source.canSearch)
  }

  @Test
  internal func itTellsWhenTheAnswerArrives() async throws {
    let source = try await connected(JiraHTTP(tickets: Self.tickets, held: []))
    var told: [PickLines] = []
    source.onChange = { told.append(source.lines) }
    source.search("login")
    try await waitForAnswer(source)
    #expect(told == [.message("Searching…"), .picks(["DEV-1 Old login"])])
  }

  /// Gives a dropped answer time to arrive, and fails when it changes the lines.
  private func expectNoChange(
    in source: TaskSource<JiraConfig>, after action: () async -> Void
  ) async throws {
    var changes = 0
    source.onChange = { changes += 1 }
    await action()
    try await Task.sleep(for: .milliseconds(50))
    #expect(changes == 0)
  }
}
