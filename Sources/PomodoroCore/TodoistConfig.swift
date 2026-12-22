import Foundation

/// The Todoist API token the app lists today's and overdue tasks with.
///
/// The app keeps it in your login Keychain, like the Jira config.
public struct TodoistConfig: TaskSourceConfig, Equatable {
  private struct Page: Decodable {
    var results: [Task]
  }

  private struct Task: Decodable {
    var content: String
    /// 4 is p1, the most urgent; 1 is p4, the default.
    var priority: Int
    var due: Due?
  }

  private struct Due: Decodable {
    /// `YYYY-MM-DD`, or a local date-time for a task with a time, so text order is date order.
    var date: String
  }

  /// Tasks due today or earlier, written in Todoist's filter syntax.
  internal static let query = "today | overdue"
  /// Enough tasks that a p1 task still makes the cut after the sort.
  internal static let fetchLimit = 100
  private static let filterURL = "https://api.todoist.com/api/v1/tasks/filter"

  /// A token from Todoist Settings > Integrations > Developer.
  public var token: String

  /// Creates a config from an API token.
  public init(token: String) {
    self.token = token
  }

  /// Asks only for the token.
  public static func connectForm(current: Self?) -> ConnectForm {
    ConnectForm(
      menuTitle: current == nil ? "Connect Todoist…" : "Todoist: connected…",
      title: "Connect Todoist",
      help: "The break lock lists tasks due today or overdue. Copy the token from the Todoist page that just opened. "
        + "It stays in your login Keychain.",
      tokenPage: "https://app.todoist.com/app/settings/integrations/developer",
      fields: [.secret(placeholder: "API token (blank disconnects)")]
    )
  }

  /// A blank token disconnects.
  public static func config(typed: [String]) -> Self? {
    let text = typed[0].trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : Self(token: text)
  }

  /// Highest priority first, then earliest due, keeping Todoist's order for ties.
  private static func byPriority(_ tasks: [Task]) -> [Task] {
    tasks.enumerated()
      .sorted { lhs, rhs in
        if lhs.element.priority != rhs.element.priority {
          return lhs.element.priority > rhs.element.priority
        }
        let (left, right) = (lhs.element.due?.date ?? "", rhs.element.due?.date ?? "")
        return left == right ? lhs.offset < rhs.offset : left < right
      }
      .map(\.element)
  }

  /// Throws when the token is blank.
  public func validate() throws(TaskSourceError) {
    guard !token.isEmpty else {
      throw .invalidConfig("Todoist needs an API token.")
    }
  }

  /// Today's and overdue tasks, p1 first.
  public func intentions(http: some HTTPClient) async throws(TaskSourceError) -> [String] {
    let page = try await Self.fetch(filterRequest(), http: http, as: Page.self)
    return Self.byPriority(page.results).prefix(Display.maxPicks).map(\.content)
  }

  internal func filterRequest() -> URLRequest {
    guard var url = URL(string: Self.filterURL) else {
      preconditionFailure("the Todoist filter URL is a valid constant")
    }
    url.append(queryItems: [
      URLQueryItem(name: "query", value: Self.query),
      URLQueryItem(name: "limit", value: String(Self.fetchLimit)),
    ])
    var request = URLRequest(url: url)
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    return request
  }
}
