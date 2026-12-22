import Foundation
import PomodoroCore

/// Answers each Todoist token with its own task, and refuses the tokens it doesn't know.
///
/// A held token gets its answer only once released, like a slow network.
internal actor TodoistHTTP: HTTPClient {
  private static let succeeded = 200
  private static let refused = 401

  private let tasks: [String: String]
  private var held: Set<String>
  private var asked: Set<String> = []

  internal init(tasks: [String: String], held: Set<String>) {
    self.tasks = tasks
    self.held = held
  }

  internal func release(_ token: String) {
    held.remove(token)
  }

  internal func waitUntilAsked(_ token: String) async throws {
    while !asked.contains(token) { try await Task.sleep(for: .milliseconds(1)) }
  }

  internal func send(_ request: URLRequest) async throws -> HTTPResponse {
    let token = request.value(forHTTPHeaderField: "Authorization")?.replacing("Bearer ", with: "") ?? ""
    asked.insert(token)
    while held.contains(token) { try await Task.sleep(for: .milliseconds(1)) }
    guard let task = tasks[token] else {
      return HTTPResponse(status: Self.refused)
    }
    let page = #"{"results": [{"content": "\#(task)", "priority": 1}]}"#
    return HTTPResponse(status: Self.succeeded, body: Data(page.utf8))
  }
}
