import Foundation
import PomodoroCore
import Testing

struct PasswordTests {
  @Test func matchesOnlyTheRightPassword() {
    let hash = PasswordHash(password: "correct horse", iterations: 1_000)
    #expect(hash.matches("correct horse"))
    #expect(!hash.matches("correct horsf"))
    #expect(!hash.matches(""))
  }

  @Test func saltsDiffer() {
    let first = PasswordHash(password: "same", iterations: 1_000)
    let second = PasswordHash(password: "same", iterations: 1_000)
    #expect(first.salt != second.salt)
    #expect(first.hash != second.hash)
    #expect(first.salt.count == 16)
  }

  @Test func sameSaltSameHash() {
    let salt = Data(repeating: 7, count: 16)
    #expect(PasswordHash(password: "x", iterations: 1_000, salt: salt) == PasswordHash(password: "x", iterations: 1_000, salt: salt))
  }

  @Test func survivesACodableRoundTrip() throws {
    let hash = PasswordHash(password: "pw", iterations: 1_000)
    let decoded = try JSONDecoder().decode(PasswordHash.self, from: JSONEncoder().encode(hash))
    #expect(decoded.matches("pw"))
  }

  @Test func defaultIterationsAreStrong() {
    #expect(PasswordHash.defaultIterations >= 600_000)
  }
}
