import Foundation
import PomodoroCore

/// A transport whose daemon never answers.
internal struct BrokenTransport: DaemonTransport {
  internal func send(_: Data) throws -> Data { throw URLError(.cannotConnectToHost) }
}
