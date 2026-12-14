import Foundation

/// A service the break lock lists intentions from, such as Jira or Todoist.
public protocol TaskSourceConfig: Codable, Sendable {
  /// Throws when the config can't work, such as a blank token.
  func validate() throws(TaskSourceError)
  /// The intentions to offer, best first, at most `Display.maxPicks`.
  func intentions(http: some HTTPClient) async throws(TaskSourceError) -> [String]
}

extension TaskSourceConfig {
  /// Sends a request and decodes its JSON answer.
  internal static func fetch<Answer: Decodable>(
    _ request: URLRequest, http: some HTTPClient, as _: Answer.Type
  ) async throws(TaskSourceError) -> Answer {
    let response: HTTPResponse
    do {
      response = try await http.send(request)
    } catch {
      throw .offline
    }
    guard response.succeeded else {
      throw .refused(status: response.status)
    }
    guard let answer = try? JSONDecoder().decode(Answer.self, from: response.body) else {
      throw .unreadable
    }
    return answer
  }
}
