import Foundation
import PomodoroCore

/// Answers each Jira site's list and searches with their own tickets, and fails the ones it doesn't know.
///
/// A question is the site's host and the searched words, or "list" for your open tickets: "old login", "new list".
/// A held question gets its answer only once released, like a slow network.
internal actor JiraHTTP: HTTPClient {
  private static let succeeded = 200
  private static let failed = 503

  private let tickets: [String: [String]]
  private var held: Set<String>
  internal private(set) var asked: [String] = []

  internal init(tickets: [String: [String]], held: Set<String>) {
    self.tickets = tickets
    self.held = held
  }

  private static func question(_ request: URLRequest) -> String {
    let url = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
    let jql = url?.queryItems?.first { $0.name == "jql" }?.value ?? ""
    let words = jql.firstMatch(of: /text ~ "(.*)\*"/).map { String($0.output.1) }
    return "\(url?.host ?? "") \(words ?? "list")"
  }

  internal func release(_ question: String) {
    held.remove(question)
  }

  internal func waitUntilAsked(_ question: String) async throws {
    while !asked.contains(question) { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// A cancelled request still answers, so a test can't pass only because the network gave up.
  internal func send(_ request: URLRequest) async -> HTTPResponse {
    let question = Self.question(request)
    asked.append(question)
    while held.contains(question) { await Task.yield() }
    guard let summaries = tickets[question] else {
      return HTTPResponse(status: Self.failed)
    }
    let issues = summaries.map { #"{"key": "DEV-1", "fields": {"summary": "\#($0)", "status": {"name": "To Do"}}}"# }
    return HTTPResponse(status: Self.succeeded, body: Data(#"{"issues": [\#(issues.joined(separator: ","))]}"#.utf8))
  }
}
