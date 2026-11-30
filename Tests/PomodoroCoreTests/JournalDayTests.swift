import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct JournalDayTests {
  @Test
  internal func usesTorontoMidnight() {
    #expect(JournalDay.of(kMorning) == "2027-01-15")
    // 04:59Z is still the evening before in Toronto.
    #expect(JournalDay.of(Date(timeIntervalSince1970: 1_799_989_140)) == "2027-01-14")
  }
}
