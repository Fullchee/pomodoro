import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct JiraConfigTests {
  private static let searchPath = "/rest/api/3/search/jql"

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
    #expect(query.first { $0.name == "fields" }?.value == "summary")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic bWVAZXhhbXBsZS5jb206dDBr")
  }

  @Test
  internal func readsEachIssueKeyAndSummary() async throws {
    let http = FakeHTTP()
    let body = #"{"issues": [{"id": "1", "key": "DEV-7", "fields": {"summary": "Fix login"}}], "isLast": true}"#
    http.route(Self.searchPath, status: 200, body: body)
    #expect(try await config().tickets(http: http) == [JiraTicket(key: "DEV-7", summary: "Fix login")])
  }

  @Test
  internal func aRefusedTokenSaysToConnectAgain() async throws {
    let http = FakeHTTP()
    http.answer(401)
    await #expect(throws: JiraError.refused(status: 401)) { try await config().tickets(http: http) }
    #expect(JiraError.refused(status: 401).description.contains("Connect Jira"))
  }

  @Test
  internal func noNetworkIsOffline() async throws {
    let http = FakeHTTP()
    http.goOffline(true)
    await #expect(throws: JiraError.offline) { try await config().tickets(http: http) }
  }

  @Test
  internal func anAnswerThatIsNotAnIssueListIsUnreadable() async throws {
    let http = FakeHTTP()
    http.route(Self.searchPath, status: 200, body: "<html>login</html>")
    await #expect(throws: JiraError.unreadable) { try await config().tickets(http: http) }
  }

  @Test(arguments: ["http://example.atlassian.net", "https://"])
  internal func onlyAnHttpsSiteIsValid(site: String) throws {
    let config = JiraConfig(site: try #require(URL(string: site)), email: "me@example.com", token: "t0k")
    #expect(throws: JiraError.self) { try config.validate() }
  }

  @Test
  internal func aBlankTokenIsInvalid() throws {
    var config = try config()
    config.token = ""
    #expect(throws: JiraError.self) { try config.validate() }
  }

  @Test
  internal func aTicketsIntentionIsItsKeyThenTitle() {
    #expect(JiraTicket(key: "DEV-7", summary: "Fix login").intention == "DEV-7 Fix login")
  }
}
