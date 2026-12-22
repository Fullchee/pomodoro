import Foundation
import Testing

@testable import PomodoroCore

/// What the Journal hears for each Timeline event.
internal struct JournalSyncTimelineTests {
  private static let zoom = CallReading(micInUse: true, cameraInUse: true, micApps: ["us.zoom.xos"])

  private static func heard(_ events: [TimelineEvent]) -> [String] {
    var sync = started()
    for event in events { record(event, in: &sync) }
    return sync.events.map { "\($0.type): \($0.detail)" }
  }

  /// What the Journal hears of the hold as a 20-minute section runs through `readings`.
  private static func heardOfAHold(_ readings: [MacReading]) throws -> [String] {
    var timeline = try working()
    return heard(readings.flatMap { timeline.catchUp($0) }).filter { $0.contains("-hold") }
  }

  @Test
  internal func breaksAndTheirExtensionsAreLogged() {
    let events: [TimelineEvent] = [
      .breakStarted(length: .seconds(300), at: at(25)),
      .breakExtended(minutes: 2, at: at(29)),
      .breakEnded(at: at(32)),
    ]
    let heard = Self.heard(events)
    #expect(heard == ["break: 5 min", "break-extended: +2 min"])
  }

  @Test
  internal func breaksAreLoggedAtTheirWallClockTime() {
    var sync = started()
    record(.breakStarted(length: .seconds(300), at: at(25)), in: &sync)
    #expect(sync.events.first?.at == minutes(25))
  }

  @Test
  internal func intentionsAndReviewsAreLogged() {
    let events: [TimelineEvent] = [
      .reviewed(label: "Write", review: .partly, at: at(25)),
      .intentionSet("Edit the intro", at: at(26)),
    ]
    let heard = Self.heard(events)
    #expect(heard == ["review: partly: Write", "intention: Edit the intro"])
  }

  @Test
  internal func aMeetingHoldWithNoCallNamesOnlyTheLabel() throws {
    let heard = try Self.heardOfAHold([
      MacReading(now: at(20), heldMeetingDay: "2027-01-15"),
      MacReading(now: at(35)),
    ])
    #expect(heard == ["meeting-hold: Code", "meeting-hold-ended: meeting ended"])
  }

  @Test
  internal func aCallHoldNamesTheMicAppsAndCamera() throws {
    let heard = try Self.heardOfAHold([
      MacReading(now: at(20), call: Self.zoom),
      MacReading(now: at(85), call: Self.zoom),
    ])
    #expect(heard == ["call-hold: Code. Mic apps: us.zoom.xos, camera on", "call-hold-ended: cap reached"])
  }

  @Test
  internal func aCallDuringAMeetingHoldNamesTheMicApps() throws {
    let heard = try Self.heardOfAHold([MacReading(now: at(20), call: Self.zoom, heldMeetingDay: "2027-01-15")])
    #expect(heard == ["meeting-hold: Code. Mic apps: us.zoom.xos, camera on"])
  }
}
