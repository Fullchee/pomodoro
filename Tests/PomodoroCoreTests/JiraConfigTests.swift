import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct JiraConfigTests {
  private static let searchPath = "/rest/api/3/search/jql"

  private static func answer(_ issues: [(key: String, status: String)]) -> String {
    let items = issues.map { issue in
      #"{"key": "\#(issue.key)", "fields": {"summary": "\#(issue.key) title", "status": {"name": "\#(issue.status)"}}}"#
    }
    return #"{"issues": [\#(items.joined(separator: ","))]}"#
  }

  private func config() throws -> JiraConfig {
    JiraConfig(site: try #require(URL(string: "https://example.atlassian.net")), email: "me@example.com", token: "t0k")
  }

  @Test
  internal func asksForYourOpenTicketsWithBasicAuth() async throws {
    let http = FakeHTTP()
    http.route(Self.searchPath, status: 200, body: #"{"issues": []}"#)
    _ = try await config().tickets(http: http)
    let request = try #require(http.requests(to: Self.searchPath).first)
    let query = try #require(request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems)
    #expect(query.first { $0.name == "jql" }?.value == JiraConfig.jql)
    #expect(query.first { $0.name == "fields" }?.value == "summary,status")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic bWVAZXhhbXBsZS5jb206dDBr")
  }

  @Test
  internal func readsEachIssueKeyAndSummary() async throws {
    let http = FakeHTTP()
    http.route(Self.searchPath, status: 200, body: Self.answer([("DEV-7", "To Do")]))
    #expect(try await config().tickets(http: http) == [JiraTicket(key: "DEV-7", summary: "DEV-7 title")])
  }

  /// Jira answers in priority order, so the input order stands for priority.
  @Test
  internal func inProgressComesFirstThenSelectedThenToDoKeepingPriorityOrder() async throws {
    let http = FakeHTTP()
    let issues = [
      ("DEV-1", "To Do"), ("DEV-2", "In Review"), ("DEV-3", "Selected for Development"),
      ("DEV-4", "In Progress"), ("DEV-5", "To Do"), ("DEV-6", "IN PROGRESS"),
    ]
    http.route(Self.searchPath, status: 200, body: Self.answer(issues))
    let keys = try await config().tickets(http: http).map(\.key)
    #expect(keys == ["DEV-4", "DEV-6", "DEV-3", "DEV-1", "DEV-5", "DEV-2"])
  }

  @Test
  internal func listsAtMostTheCapAfterSorting() async throws {
    let http = FakeHTTP()
    let toDo = (1...Display.maxPicks).map { ("DEV-\($0)", "To Do") }
    http.route(Self.searchPath, status: 200, body: Self.answer(toDo + [("DEV-99", "In Progress")]))
    let keys = try await config().tickets(http: http).map(\.key)
    #expect(keys.count == Display.maxPicks)
    #expect(keys.first == "DEV-99")
  }

  @Test
  internal func asksJiraForHighestPriorityFirst() {
    #expect(JiraConfig.jql.hasSuffix("ORDER BY priority DESC, updated DESC"))
  }

  @Test
  internal func searchMatchesTheTextWithTheLastWordAsAPrefix() {
    #expect(
      JiraConfig.searchJQL(#"fix "log-in"#)
        == #"(text ~ "fix log in*") AND statusCategory != Done ORDER BY updated DESC"#
    )
  }

  @Test
  internal func searchForAKeyAlsoMatchesThatKey() {
    #expect(JiraConfig.searchJQL(" dev-12 ").contains("OR key = DEV-12)"))
  }

  @Test
  internal func searchListsAtMostTheCapInJirasOrder() async throws {
    let http = FakeHTTP()
    let issues = (1...Display.maxPicks + 1).map { ("DEV-\($0)", "To Do") }
    http.route(Self.searchPath, status: 200, body: Self.answer(issues))
    let found = try await config().search("login", http: http)
    #expect(found.count == Display.maxPicks)
    #expect(found.first == "DEV-1 DEV-1 title")
    let request = try #require(http.requests(to: Self.searchPath).first)
    let query = try #require(request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems)
    #expect(query.first { $0.name == "jql" }?.value == JiraConfig.searchJQL("login"))
  }

  @Test
  internal func aRefusedTokenSaysWhereANewOneGoes() async throws {
    let http = FakeHTTP()
    http.answer(401)
    await #expect(throws: TaskSourceError.refused(status: 401)) { try await config().tickets(http: http) }
    #expect(TaskSourceError.refused(status: 401).description.contains("The menu bar takes a new one"))
  }

  @Test
  internal func noNetworkIsOffline() async throws {
    let http = FakeHTTP()
    http.goOffline(true)
    await #expect(throws: TaskSourceError.offline) { try await config().tickets(http: http) }
  }

  @Test
  internal func anAnswerThatIsNotAnIssueListIsUnreadable() async throws {
    let http = FakeHTTP()
    http.route(Self.searchPath, status: 200, body: "<html>login</html>")
    await #expect(throws: TaskSourceError.unreadable) { try await config().tickets(http: http) }
  }

  @Test(arguments: ["http://example.atlassian.net", "https://"])
  internal func onlyAnHttpsSiteIsValid(site: String) throws {
    let config = JiraConfig(site: try #require(URL(string: site)), email: "me@example.com", token: "t0k")
    #expect(throws: TaskSourceError.self) { try config.validate() }
  }

  @Test
  internal func aBlankTokenIsInvalid() throws {
    var config = try config()
    config.token = ""
    #expect(throws: TaskSourceError.self) { try config.validate() }
  }

  @Test
  internal func theFirstConnectFormSuggestsASiteAndEmail() {
    let form = JiraConfig.connectForm(current: nil)
    #expect(form.menuTitle == "Connect Jira…")
    #expect(form.title == "Connect Jira")
    #expect(form.tokenPage == "https://id.atlassian.com/manage-profile/security/api-tokens")
    #expect(form.fields.map(\.value) == ["https://citylitics.atlassian.net", "fullcheez@citylitics.com", ""])
    #expect(form.fields.map(\.isSecret) == [false, false, true])
  }

  @Test
  internal func theConnectFormOfAConnectedJiraShowsItsSiteAndEmailButNotItsToken() throws {
    let form = JiraConfig.connectForm(current: try config())
    #expect(form.menuTitle == "Jira: me@example.com…")
    #expect(form.fields.map(\.value) == ["https://example.atlassian.net", "me@example.com", ""])
  }

  @Test
  internal func typedValuesAreTrimmed() throws {
    let typed = [" https://example.atlassian.net ", "me@example.com ", " t0k"]
    #expect(JiraConfig.config(typed: typed) == (try config()))
  }

  @Test
  internal func aBlankTypedSiteDisconnects() {
    #expect(JiraConfig.config(typed: ["  ", "me@example.com", "t0k"]) == nil)
  }

  @Test(arguments: [["https://exa mple", "me@example.com", "t0k"], ["https://[", "me@example.com", "t0k"]])
  internal func anUnreadableTypedSiteIsRefusedNotADisconnect(typed: [String]) throws {
    let config = try #require(JiraConfig.config(typed: typed))
    #expect(throws: TaskSourceError.self) { try config.validate() }
  }

  @Test
  internal func aBlankTypedTokenIsRefusedNotADisconnect() throws {
    let config = try #require(JiraConfig.config(typed: ["https://example.atlassian.net", "me@example.com", " "]))
    #expect(throws: TaskSourceError.self) { try config.validate() }
  }

  @Test
  internal func aTicketsIntentionIsItsKeyThenTitle() {
    #expect(JiraTicket(key: "DEV-7", summary: "Fix login").intention == "DEV-7 Fix login")
  }

  @Test(arguments: [
    ("DEV-12 Fix login", "DEV-12"), ("DEV-12", "DEV-12"), ("AB2_C-7: notes", "AB2_C-7"), ("Fix DEV-12", nil),
    ("Export as UTF-8", nil), ("dev-12 lowercase", nil), ("DEV-012 leading zero", nil), ("DEV-12x", nil),
    ("Write docs", nil),
  ])
  internal func aWorkSessionLinksToTheTicketItsLabelStartsWith(label: String, key: String?) throws {
    let page = key.map { "https://example.atlassian.net/browse/\($0)" }
    #expect(try config().ticketPage(label: label)?.absoluteString == page)
  }

  /// `./setup.sh` pipes this shape to `Pomodoro --connect-jira`.
  @Test
  internal func decodesTheConfigSetupPipesIn() throws {
    let json = #"{"site":"https://example.atlassian.net","email":"me@example.com","token":"t0k"}"#
    #expect(try JSONDecoder().decode(JiraConfig.self, from: Data(json.utf8)) == config())
  }
}
