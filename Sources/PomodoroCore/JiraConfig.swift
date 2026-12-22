public import Foundation

/// The Jira Cloud site and API token the app lists your tickets with.
///
/// The app keeps it in your login Keychain, since the token is yours and not a lock setting.
public struct JiraConfig: SearchableTaskSourceConfig, Equatable {
  private struct SearchAnswer: Decodable {
    var issues: [Issue]
  }

  private struct Issue: Decodable {
    var key: String
    var fields: Fields
  }

  private struct Fields: Decodable {
    var summary: String
    var status: Status
  }

  private struct Status: Decodable {
    var name: String
  }

  /// Enough open issues that a low-priority one in progress still makes the cut after the status sort.
  internal static let fetchLimit = 100
  /// Open issues assigned to you, highest priority first; Jira ranks priorities by the site's priority scheme.
  internal static let jql = "assignee = currentUser() AND statusCategory != Done ORDER BY priority DESC, updated DESC"
  /// Statuses listed first, in this order; any other open status follows them.
  internal static let statusOrder = ["in progress", "selected for development", "to do"]

  /// The site, such as `https://example.atlassian.net`.
  public var site: URL
  /// The Atlassian account email the token belongs to.
  public var email: String
  /// An API token from id.atlassian.com.
  public var token: String

  /// Creates a config from the site, account email and API token.
  public init(site: URL, email: String, token: String) {
    self.site = site
    self.email = email
    self.token = token
  }

  /// Groups issues by `statusOrder`, keeping Jira's priority order inside each group.
  private static func byStatus(_ issues: [Issue]) -> [Issue] {
    func rank(_ issue: Issue) -> Int {
      statusOrder.firstIndex(of: issue.fields.status.name.lowercased()) ?? statusOrder.count
    }
    return issues.enumerated()
      .sorted { lhs, rhs in (rank(lhs.element), lhs.offset) < (rank(rhs.element), rhs.offset) }
      .map(\.element)
  }

  /// Open issues on the site whose text matches `text`, the last word as a prefix, most recently updated first.
  ///
  /// Lucene operators such as `-` or `"` break Jira's text search, so only letters and digits reach it.
  internal static func searchJQL(_ text: String) -> String {
    let words = text.split { !$0.isLetter && !$0.isNumber }
    var clauses = words.isEmpty ? [] : ["text ~ \"\(words.joined(separator: " "))*\""]
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    if trimmed.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]*-[0-9]+/) != nil { clauses.append("key = \(trimmed.uppercased())") }
    let match = clauses.isEmpty ? "" : "(\(clauses.joined(separator: " OR "))) AND "
    return "\(match)statusCategory != Done ORDER BY updated DESC"
  }

  /// The issue's page on the site, such as `https://example.atlassian.net/browse/DEV-12`.
  public func browseURL(key: String) -> URL {
    site.appending(path: "browse/\(key)")
  }

  /// The token is a secret, so only https is accepted.
  public func validate() throws(TaskSourceError) {
    guard site.scheme == "https", site.host() != nil else {
      throw .invalidConfig("The Jira site must be https, such as https://example.atlassian.net")
    }
    guard !email.isEmpty, !token.isEmpty else {
      throw .invalidConfig("Jira needs both the account email and an API token.")
    }
  }

  /// Your open tickets: In Progress, then Selected for Development, then To Do, each highest priority first.
  public func tickets(http: some HTTPClient) async throws(TaskSourceError) -> [JiraTicket] {
    let answer = try await Self.fetch(
      searchRequest(jql: Self.jql, limit: Self.fetchLimit), http: http, as: SearchAnswer.self
    )
    return Self.byStatus(answer.issues).prefix(Display.maxPicks).map { issue in
      JiraTicket(key: issue.key, summary: issue.fields.summary)
    }
  }

  /// Open tickets on the site that match `text`, as "KEY Title".
  public func search(_ text: String, http: some HTTPClient) async throws(TaskSourceError) -> [String] {
    let answer = try await Self.fetch(
      searchRequest(jql: Self.searchJQL(text), limit: Display.maxPicks), http: http, as: SearchAnswer.self
    )
    return answer.issues.prefix(Display.maxPicks).map { issue in
      JiraTicket(key: issue.key, summary: issue.fields.summary).intention
    }
  }

  /// Each ticket as "KEY Title".
  public func intentions(http: some HTTPClient) async throws(TaskSourceError) -> [String] {
    try await tickets(http: http).map(\.intention)
  }

  internal func searchRequest(jql: String, limit: Int) -> URLRequest {
    var url = site.appending(path: "rest/api/3/search/jql")
    url.append(queryItems: [
      URLQueryItem(name: "jql", value: jql),
      URLQueryItem(name: "fields", value: "summary,status"),
      URLQueryItem(name: "maxResults", value: String(limit)),
    ])
    var request = URLRequest(url: url)
    let credentials = Data("\(email):\(token)".utf8).base64EncodedString()
    request.setValue("Basic \(credentials)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    return request
  }
}
