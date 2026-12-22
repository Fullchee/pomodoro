import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct TodoistConfigTests {
  private static let filterPath = "/api/v1/tasks/filter"

  private static func task(_ content: String, priority: Int, due: String = "2026-12-08") -> String {
    #"{"content": "\#(content)", "priority": \#(priority), "due": {"date": "\#(due)"}}"#
  }

  private static func answer(_ tasks: [String]) -> String {
    #"{"results": [\#(tasks.joined(separator: ","))], "next_cursor": null}"#
  }

  @Test
  internal func asksForTodayAndOverdueWithABearerToken() async throws {
    let http = FakeHTTP()
    http.route(Self.filterPath, status: 200, body: #"{"results": []}"#)
    _ = try await TodoistConfig(token: "t0k").intentions(http: http)
    let request = try #require(http.requests(to: Self.filterPath).first)
    let query = try #require(request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems)
    #expect(request.url?.host() == "api.todoist.com")
    #expect(query.first { $0.name == "query" }?.value == "today | overdue")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer t0k")
  }

  /// Todoist's priority 4 is p1, the most urgent.
  @Test
  internal func p1ComesFirstThenEarliestDue() async throws {
    let http = FakeHTTP()
    let tasks = [
      Self.task("Inbox zero", priority: 1), Self.task("Ship", priority: 4), Self.task("Report", priority: 2),
      Self.task("Overdue p1", priority: 4, due: "2026-12-01"), Self.task("Tax", priority: 2, due: "2026-12-07"),
    ]
    http.route(Self.filterPath, status: 200, body: Self.answer(tasks))
    let picks = try await TodoistConfig(token: "t").intentions(http: http)
    #expect(picks == ["Overdue p1", "Ship", "Tax", "Report", "Inbox zero"])
  }

  @Test
  internal func listsAtMostTheCap() async throws {
    let http = FakeHTTP()
    let tasks = (0...Display.maxPicks).map { Self.task("Task \($0)", priority: 1) }
    http.route(Self.filterPath, status: 200, body: Self.answer(tasks))
    #expect(try await TodoistConfig(token: "t").intentions(http: http).count == Display.maxPicks)
  }

  @Test
  internal func aRefusedTokenThrows() async {
    let http = FakeHTTP()
    http.answer(401)
    await #expect(throws: TaskSourceError.refused(status: 401)) {
      try await TodoistConfig(token: "bad").intentions(http: http)
    }
  }

  @Test
  internal func aBlankTokenIsInvalid() {
    #expect(throws: TaskSourceError.self) { try TodoistConfig(token: "").validate() }
  }

  @Test
  internal func theConnectFormAsksOnlyForAToken() {
    let form = TodoistConfig.connectForm(current: nil)
    #expect(form.menuTitle == "Connect Todoist…")
    #expect(form.title == "Connect Todoist")
    #expect(form.tokenPage == "https://app.todoist.com/app/settings/integrations/developer")
    #expect(form.fields.map(\.isSecret) == [true])
  }

  @Test
  internal func theConnectFormOfAConnectedTodoistDoesNotShowItsToken() {
    let form = TodoistConfig.connectForm(current: TodoistConfig(token: "t0k"))
    #expect(form.menuTitle == "Todoist: connected…")
    #expect(form.fields.map(\.value) == [""])
  }

  @Test
  internal func aTypedTokenIsTrimmed() {
    #expect(TodoistConfig.config(typed: [" t0k "]) == TodoistConfig(token: "t0k"))
  }

  @Test
  internal func aBlankTypedTokenDisconnects() {
    #expect(TodoistConfig.config(typed: ["  "]) == nil)
  }

  /// `./setup.sh` pipes this shape to `Pomodoro --connect-todoist`.
  @Test
  internal func decodesTheConfigSetupPipesIn() throws {
    let json = #"{"token":"t0k"}"#
    #expect(try JSONDecoder().decode(TodoistConfig.self, from: Data(json.utf8)) == TodoistConfig(token: "t0k"))
  }
}
