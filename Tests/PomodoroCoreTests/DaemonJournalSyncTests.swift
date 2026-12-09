import Foundation
import Testing

@testable import PomodoroCore

private let kNowPath = "/api/pomodoro/now/mac"

@Suite
internal struct DaemonJournalSyncTests {
  @Test
  internal func aSectionClaimsThenUploadsWhenItEnds() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.plan(Plan(task: "Ship", sections: [PlannedSection(label: "Code", minutes: 10)])))
    await daemon.service.deliver()
    let start = try #require(try bodies(daemon.http, kNowPath).first)
    #expect(start["label"] as? String == "Code")
    #expect(start["startedAt"] as? String == "2027-01-15T08:00:00Z")
    #expect(start["endedAt"] is NSNull)
    #expect(daemon.http.requests(to: kUploadPath).isEmpty)

    daemon.fakeClock.advance(by: .seconds(300))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    let end = try #require(try bodies(daemon.http, kNowPath).last)
    #expect(end["endedAt"] as? String == "2027-01-15T08:05:00Z")
    let upload = try #require(try bodies(daemon.http, kUploadPath).first)
    let section = try #require((upload["sections"] as? [[String: Any]])?.first)
    #expect(section["task"] as? String == "Ship")
    #expect(section["outcome"] as? String == "done")
    #expect((upload["events"] as? [[String: Any]])?.map { $0["type"] as? String } == ["break"])
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kUploadPath).count == 1)
  }

  @Test
  internal func offlineQueuesThenRetriesAfterAMinute() async throws {
    let daemon = try await syncing()
    daemon.http.goOffline(true)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    // The busy read goes first and fails, so the pass stops there.
    #expect(daemon.http.requests.count == 1)
    await daemon.service.deliver()
    #expect(daemon.http.requests.count == 1)
    #expect(try daemon.store.loadJournal()?.claims.count == 1)

    daemon.http.goOffline(false)
    daemon.fakeClock.advance(by: DaemonService.journalRetry)
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kNowPath).count == 1)
    #expect(try daemon.store.loadJournal()?.claims.isEmpty == true)
  }

  @Test
  internal func aServerErrorBacksOff() async throws {
    let daemon = try await syncing()
    daemon.http.route(kNowPath, status: 503, body: "")
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kNowPath).count == 1)
    #expect(
      daemon.log.all.contains { if case .deliveryFailed(let detail) = $0 { detail.contains("503") } else { false } })
  }

  @Test
  internal func aRefusedUploadIsDroppedAndLogged() async throws {
    let daemon = try await syncing()
    daemon.http.route(kUploadPath, status: 400, body: #"{"error":"invalid pomodoro upload"}"#)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kUploadPath).count == 1)
    #expect(daemon.log.all.contains { if case .journalRefused = $0 { true } else { false } })
  }

  @Test
  internal func anotherDevicesTimelineKeepsTheSectionLocal() async throws {
    let daemon = try await syncing()
    daemon.http.route(kNowPath, status: 409, body: #"{"error":"not claimed","now":{"state":"break"}}"#)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    #expect(try daemon.store.loadJournal()?.claims.isEmpty == true)
    #expect(await daemon.status()?.phase == .working)
    #expect(
      daemon.log.all.contains { entry in
        if case .journalRefused(let why) = entry { why.contains("another device") } else { false }
      })
  }

  @Test
  internal func tamperAndCallHoldsGoUpAsEvents() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    _ = await daemon.poll(.onZoom)
    daemon.fakeClock.advance(by: .seconds(60))
    _ = await daemon.poll(.quiet)
    _ = await daemon.app(.report(.lockEscaped(reason: "test")))
    await daemon.service.deliver()
    let types = try bodies(daemon.http, kUploadPath).flatMap { ($0["events"] as? [[String: Any]]) ?? [] }
      .compactMap { $0["type"] as? String }
    #expect(types == ["call-hold", "call-hold-ended", "break", "tamper-lock-escaped"])
    let hold = try #require(try bodies(daemon.http, kUploadPath).first?["events"] as? [[String: Any]])
    #expect((hold.first?["detail"] as? String) == "Code. Mic apps: us.zoom.xos")
  }

  @Test
  internal func aConflictOnAnUploadIsRetried() async throws {
    let daemon = try await syncing()
    daemon.http.route(kUploadPath, status: 409, body: "")
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    #expect(try daemon.store.loadJournal()?.sections.count == 1)
    daemon.http.route(kUploadPath, status: 200, body: "")
    daemon.fakeClock.advance(by: DaemonService.journalRetry)
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kUploadPath).count == 2)
    #expect(try daemon.store.loadJournal()?.sections.isEmpty == true)
  }

  @Test
  internal func repeatedTamperInABurstGoesUpOnce() async throws {
    let daemon = try await syncing()
    _ = await daemon.app(.report(.lockEscaped(reason: "a")))
    _ = await daemon.app(.report(.lockEscaped(reason: "b")))
    #expect(try daemon.store.loadJournal()?.events.map(\.type) == ["tamper-lock-escaped"])
  }

  @Test(arguments: [
    (CallReading(micInUse: false, cameraInUse: true, micApps: []), "Code. Mic apps: none, camera on"),
    (CallReading(micInUse: true, cameraInUse: false, micApps: nil), "Code. Mic apps: unknown"),
  ])
  internal func callHoldDetailNamesTheDevices(call: CallReading, detail: String) async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    _ = await daemon.poll(Activity(idleSeconds: Activity.quiet.idleSeconds, call: call))
    #expect(try daemon.store.loadJournal()?.events.first?.detail == detail)
  }

  @Test
  internal func aTakeoverNeverClaimsTheAutoStart() async throws {
    let daemon = try await syncing()
    _ = await daemon.app(.setIntention("Code"))
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kNowPath).isEmpty)
    daemon.fakeClock.advance(by: .seconds(60))
    _ = await daemon.cli(.start(minutes: 20, label: "Real"))
    await daemon.service.deliver()
    let claims = try bodies(daemon.http, kNowPath)
    #expect(claims.map { $0["label"] as? String } == ["Real"])
    #expect(claims.first?["startedAt"] as? String == "2027-01-15T08:00:00Z")
  }

  @Test
  internal func anUnreplacedAutoStartClaimsAfterTheWindow() async throws {
    let daemon = try await syncing()
    _ = await daemon.app(.setIntention("Code"))
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.service.tick()
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    await daemon.service.deliver()
    #expect(try bodies(daemon.http, kNowPath).map { $0["label"] as? String } == ["Code"])
  }

  @Test
  internal func aRestartInANewBootForgetsTheOpenSection() async throws {
    let first = try await syncing()
    _ = await first.cli(.start(minutes: 10, label: "Code"))
    #expect(try first.store.loadJournal()?.open != nil)
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(try second.store.loadJournal()?.open == nil)
    #expect(try second.store.loadJournal()?.claims.count == 1)
  }
}
