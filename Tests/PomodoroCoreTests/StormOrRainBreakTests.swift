import Foundation
import Testing

@testable import PomodoroCore

private func ranOut(minutes: Int, zone: CheckInZone?) throws -> Timeline {
  var timeline = try working(minutes: minutes, autoStarted: false)
  timeline.checkInZone = zone
  _ = timeline.catchUp(MacReading(now: at(Double(minutes))))
  return timeline
}

@Suite
internal struct StormOrRainBreakTests {
  @Test(arguments: [(CheckInZone.storm, 10), (.rain, 10), (.cloud, 5), (.sun, 5), (nil, 5)] as [(CheckInZone?, Int)])
  internal func aStormOrRainDayAddsMinutesToTheBreak(zone: CheckInZone?, minutes: Int) throws {
    #expect(breakOf(try ranOut(minutes: 25, zone: zone))?.endsAt == at(Double(25 + minutes)))
  }

  @Test(arguments: [(CheckInZone.storm, 15), (.rain, 15), (.sun, 10)])
  internal func theExtraMinutesStackWithTheScaledBreak(zone: CheckInZone, minutes: Int) throws {
    #expect(breakOf(try ranOut(minutes: 45, zone: zone))?.endsAt == at(Double(45 + minutes)))
  }

  @Test
  internal func theSettingSetsTheMinutes() throws {
    var timeline = Timeline(rules: try Rules().setting("stormOrRainExtraBreakMinutes", to: 12))
    timeline.checkInZone = .rain
    _ = try timeline.start(.single(label: "Code", minutes: 20), at: at(0))
    #expect(Status(timeline, at: at(1)).section?.breakMinutes == 17)
    let events = try timeline.finishSection(at: at(20))
    #expect(events.last == .breakStarted(length: .seconds(17 * 60), at: at(20)))
  }

  @Test
  internal func everyPredictionCountsTheExtraMinutes() throws {
    var timeline = Timeline()
    timeline.checkInZone = .storm
    let started = try timeline.start(.single(label: "Code", minutes: 20), at: at(0))
    #expect(
      started.last
        == .sectionStarted(label: "Code", length: SectionLength(minutes: 20, breakMinutes: 10), at: at(0)))
    let extended = try timeline.extend(at: at(5))
    #expect(
      extended.last
        == .sectionExtended(label: "Code", length: SectionLength(minutes: 50, breakMinutes: 20), at: at(5)))
  }

  @Test
  internal func restingTakesTheLongerBreak() throws {
    var idle = try working(minutes: 25, autoStarted: false)
    idle.checkInZone = .storm
    #expect(idle.catchUp(MacReading(now: at(10.9), idleSince: at(1))).isEmpty)
    #expect(!idle.catchUp(MacReading(now: at(11), idleSince: at(1))).isEmpty)

    var asleep = try working(minutes: 25, autoStarted: false)
    asleep.checkInZone = .storm
    #expect(asleep.catchUp(MacReading(now: at(10), slept: .seconds(9 * 60))).isEmpty)
    #expect(!asleep.catchUp(MacReading(now: at(20), slept: .seconds(10 * 60))).isEmpty)
  }

  @Test
  internal func theLongerBreakStillEndsBeforeTheNextEvent() throws {
    var timeline = try working(minutes: 25, autoStarted: false)
    timeline.checkInZone = .rain
    _ = timeline.catchUp(MacReading(now: at(1), nextEventAt: at(35)))
    #expect(timeline.remaining(at: at(1)) == .seconds(19 * 60))
  }

  @Test(arguments: [
    (CheckInZone.storm, "Break: 10 min, after 25 min of work and a Storm Check-in"),
    (.rain, "Break: 10 min, after 25 min of work and a Rain Check-in"),
    (.sun, "Break: 5 min, after 25 min of work"),
  ])
  internal func theBreakLockSaysWhyTheBreakIsLonger(zone: CheckInZone, heading: String) throws {
    var timeline = try ranOut(minutes: 25, zone: zone)
    // A Check-in answered on this Break counts from the next one.
    timeline.checkInZone = zone == .sun ? .storm : .sun
    let status = Status(timeline, at: at(26))
    let screen = AppScreen(
      status: status, elapsed: .zero, daemonUnreachable: false, extendPending: false, rest: BreakRest()
    )
    #expect(screen.lock?.lines.first == heading)
  }

  @Test
  internal func aBreakSavedBeforeThisSettingStillLoads() throws {
    let rest = try #require(breakOf(try ranOut(minutes: 25, zone: .storm)))
    var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(rest)) as? [String: Any])
    #expect(json["lengthenedBy"] as? String == "storm")
    json["lengthenedBy"] = nil
    let old = try JSONDecoder().decode(ActiveBreak.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(old.lengthenedBy == nil)
    #expect(old.endsAt == rest.endsAt)
  }

  @Test(arguments: [(1, 10), (3, 10), (8, 5)])
  internal func aCheckInLengthensTheNextBreak(score: Int, minutes: Int) async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    guard case .status(let answered) = await daemon.app(.checkIn(score: score)) else {
      Issue.record("expected a status")
      return
    }
    #expect(answered.section?.breakMinutes == 5)
    _ = await daemon.app(.setIntention("Next"))
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Next"))
    daemon.fakeClock.advance(by: .seconds(10 * 60))
    let status = await daemon.poll(.quiet)
    #expect(status?.phase == .onBreak)
    #expect(status?.section?.breakMinutes == minutes)
  }

  @Test
  internal func aSleepPastMidnightKeepsTheLongerBreak() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    _ = await daemon.app(.checkIn(score: 1))
    _ = await daemon.app(.setIntention("Next"))
    let midnight = try #require(ISO8601DateFormatter().date(from: "2027-01-16T00:00:00-05:00"))
    let untilMidnight = midnight.timeIntervalSince(daemon.host.wallClock)
    daemon.fakeClock.advance(by: .seconds(untilMidnight - 12 * 60))
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Next"))
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll(.quiet)
    daemon.fakeClock.sleep(for: .seconds(9 * 60))
    let onBreak = await daemon.poll(.quiet)
    #expect(onBreak?.phase == .onBreak)
    #expect(onBreak?.section?.breakMinutes == 10)
    #expect(onBreak?.section?.breakLengthenedBy == .storm)

    _ = await daemon.app(.setIntention("Today"))
    daemon.fakeClock.advance(by: .seconds(10 * 60))
    _ = await daemon.poll(.quiet)
    let started = await daemon.cli(.start(minutes: 10, label: "Today"))
    guard case .status(let today) = started else {
      Issue.record("expected a status")
      return
    }
    #expect(today.section?.breakMinutes == 5)
  }
}
