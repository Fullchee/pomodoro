import Foundation
import Testing

@testable import PomodoroCore

/// What the Journal hears for each Timeline event.
internal struct JournalSyncTimelineTests {
  private static let zoom = CallReading(micInUse: true, cameraInUse: true, micApps: ["us.zoom.xos"])

  private static func heard(_ events: [TimelineEvent], call: CallReading?) -> [String] {
    var sync = started()
    for event in events { sync.record(event, autoStarted: false, call: call, wall: journalWall) }
    return sync.events.map { "\($0.type): \($0.detail)" }
  }

  @Test
  internal func breaksAndTheirExtensionsAreLogged() {
    let events: [TimelineEvent] = [
      .breakStarted(length: .seconds(300), at: at(25)),
      .breakExtended(minutes: 2, at: at(29)),
      .breakEnded(at: at(32)),
    ]
    let heard = Self.heard(events, call: nil)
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
    let heard = Self.heard(events, call: nil)
    #expect(heard == ["review: partly: Write", "intention: Edit the intro"])
  }

  @Test
  internal func aMeetingHoldWithNoCallNamesOnlyTheLabel() {
    let events: [TimelineEvent] = [
      .callHoldStarted(label: "Sprint planning", reason: .meeting, at: at(25)),
      .callHoldEnded(reason: .meeting, capReached: false, at: at(40)),
    ]
    let heard = Self.heard(events, call: nil)
    #expect(heard == ["meeting-hold: Sprint planning", "meeting-hold-ended: meeting ended"])
  }

  @Test
  internal func aCallHoldNamesTheMicAppsAndCamera() {
    let heard = Self.heard(
      [
        .callHoldStarted(label: "Write", reason: .call, at: at(25)),
        .callHoldEnded(reason: .call, capReached: true, at: at(85)),
      ],
      call: Self.zoom
    )
    #expect(heard == ["call-hold: Write. Mic apps: us.zoom.xos, camera on", "call-hold-ended: cap reached"])
  }

  @Test
  internal func aCallHoldWithNoReadingHasUnknownMicApps() {
    let heard = Self.heard([.callHoldStarted(label: "Write", reason: .call, at: at(25))], call: nil)
    #expect(heard == ["call-hold: Write. Mic apps: unknown"])
  }

  @Test
  internal func aCallDuringAMeetingHoldNamesTheMicApps() {
    let heard = Self.heard([.callHoldStarted(label: "Standup", reason: .meeting, at: at(25))], call: Self.zoom)
    #expect(heard == ["meeting-hold: Standup. Mic apps: us.zoom.xos, camera on"])
  }
}
