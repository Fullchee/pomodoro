import Foundation
import Synchronization
import Testing

@testable import PomoCLI
@testable import PomodoroCore

internal struct SilentHTTP: HTTPClient {
  private static let okStatus = 200

  internal func send(_: URLRequest) -> HTTPResponse { HTTPResponse(status: Self.okStatus) }
}
