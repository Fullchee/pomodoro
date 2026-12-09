public import Foundation

/// The Jira Cloud site and API token the app lists your tickets with.
///
/// The app keeps it in your login Keychain, since the token is yours and not a lock setting.
public struct JiraConfig: Codable, Equatable, Sendable {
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

  /// The most tickets the lock lists.
  public static let maxTickets = 15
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
    let response: HTTPResponse
    do {
      response = try await http.send(searchRequest())
    } catch {
      throw .offline
    }
    guard response.succeeded else {
      throw .refused(status: response.status)
    }
    guard let answer = try? JSONDecoder().decode(SearchAnswer.self, from: response.body) else {
      throw .unreadable
    }
    return Self.byStatus(answer.issues).prefix(Self.maxTickets).map { issue in
      JiraTicket(key: issue.key, summary: issue.fields.summary)
    }
  }

  internal func searchRequest() -> URLRequest {
    var url = site.appending(path: "rest/api/3/search/jql")
    url.append(queryItems: [
      URLQueryItem(name: "jql", value: Self.jql),
      URLQueryItem(name: "fields", value: "summary,status"),
      URLQueryItem(name: "maxResults", value: String(Self.fetchLimit)),
    ])
    var request = URLRequest(url: url)
    let credentials = Data("\(email):\(token)".utf8).base64EncodedString()
    request.setValue("Basic \(credentials)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    return request
  }
}
