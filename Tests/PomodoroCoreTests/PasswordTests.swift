import Foundation
import PomodoroCore
import Testing

internal struct PasswordTests {
  @Test
  internal func matchesOnlyTheRightPassword() {
    let hash = PasswordHash(password: "correct horse", iterations: 1_000)
    #expect(hash.matches("correct horse"))
    #expect(!hash.matches("correct horsf"))
    #expect(!hash.matches(""))
  }

  @Test
  internal func saltsDiffer() {
    let first = PasswordHash(password: "same", iterations: 1_000)
    let second = PasswordHash(password: "same", iterations: 1_000)
    #expect(first.salt != second.salt)
    #expect(first.hash != second.hash)
    #expect(first.salt.count == 16)
  }

  @Test
  internal func sameSaltSameHash() {
    let salt = Data(repeating: 7, count: 16)
    let first = PasswordHash(password: "x", iterations: 1_000, salt: salt)
    let second = PasswordHash(password: "x", iterations: 1_000, salt: salt)
    #expect(first == second)
  }

  @Test
  internal func survivesACodableRoundTrip() throws {
    let hash = PasswordHash(password: "pw", iterations: 1_000)
    let decoded = try JSONDecoder().decode(PasswordHash.self, from: JSONEncoder().encode(hash))
    #expect(decoded.matches("pw"))
  }

  @Test
  internal func defaultIterationsAreStrong() {
    #expect(PasswordHash.defaultIterations >= 600_000)
  }
}
