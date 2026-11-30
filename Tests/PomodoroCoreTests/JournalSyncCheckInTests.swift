import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct JournalSyncCheckInTests {
  @Test
  internal func dueOncePerInterval() {
    var sync = JournalSync()
    #expect(sync.checkInDue(at: kMorning, intervalHours: 2))
    sync.checkIn(score: 7, doing: "Write", at: kMorning)
    #expect(!sync.checkInDue(at: minutes(119), intervalHours: 2))
    #expect(sync.checkInDue(at: minutes(120), intervalHours: 2))
  }

  @Test
  internal func skippingAlsoWaitsTheInterval() {
    var sync = JournalSync()
    sync.skipCheckIn(at: kMorning)
    #expect(!sync.checkInDue(at: minutes(60), intervalHours: 2))
    #expect(sync.checkIns.isEmpty)
    #expect(sync.newestCheckIn == nil)
  }

  @Test
  internal func aClockMovedBackDoesNotHideThePicker() {
    var sync = JournalSync()
    sync.skipCheckIn(at: kMorning)
    #expect(sync.checkInDue(at: minutes(-10), intervalHours: 2))
  }

  @Test
  internal func theZoneIsTodaysNewest() {
    var sync = JournalSync()
    #expect(sync.zone(on: "2027-01-15") == nil)
    sync.checkIn(score: 2, doing: "Write", at: kMorning)
    sync.checkIn(score: 4, doing: "Write", at: minutes(150))
    #expect(sync.zone(on: "2027-01-15") == .rain)
    #expect(sync.zone(on: "2027-01-16") == nil)
    #expect(sync.checkIns.map(\.score) == [2, 4])
  }
}
