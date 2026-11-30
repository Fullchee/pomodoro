import Foundation
@testable import PomodoroCore
import Testing

private let busyPath = "/api/plan/busy/mac"
private let uploadPath = "/api/pomodoro/mac"
private let nowPath = "/api/pomodoro/now/mac"
private let checkInPath = "/api/check-ins/mac"

/// A daemon with the Journal set up and an empty calendar.
private func syncing(busy: String = #"{"status":"ok","busy":[]}"#) async throws -> Harness {
  let daemon = try Harness()
  daemon.http.route(busyPath, status: 200, body: busy)
  _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
  #expect(await daemon.cli(.setJournal(journalConfig, password: "holder")) == .ok)
  return daemon
}

private func bodies(_ http: FakeHTTP, _ path: String) throws -> [[String: Any]] {
  try http.requests(to: path).map(json)
}

/// A section that ran out, so the break lock is up with the app attached.
private func onBreak(_ daemon: Harness, label: String = "Code") async {
  _ = await daemon.poll()
  _ = await daemon.cli(.start(minutes: 10, label: label))
  daemon.fakeClock.advance(by: .seconds(600))
  _ = await daemon.poll()
}

struct DaemonJournalSetupTests {
  @Test func needsThePassword() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.setJournal(journalConfig, password: "x")) == .failure(.passwordNotSet))
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    #expect(await daemon.cli(.setJournal(journalConfig, password: "x")) == .failure(.wrongPassword))
  }

  @Test func refusesABadConfig() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    var config = journalConfig
    config.device = "My Mac"
    guard case .failure(.invalidJournal) = await daemon.cli(.setJournal(config, password: "holder")) else {
      Issue.record("expected the device name to be refused")
      return
    }
  }

  @Test func savedInTheConfigAndLogged() async throws {
    let daemon = try await syncing()
    #expect(try daemon.store.loadConfig()?.journal == journalConfig)
    #expect(daemon.log.all.contains(.journalSet))
  }

  @Test func turningItOffStopsSync() async throws {
    let daemon = try await syncing()
    #expect(await daemon.cli(.setJournal(nil, password: "holder")) == .ok)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    #expect(daemon.http.requests.isEmpty)
  }
}

struct DaemonJournalSyncTests {
  @Test func aSectionClaimsThenUploadsWhenItEnds() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll()
    _ = await daemon.cli(.plan(Plan(task: "Ship", sections: [PlannedSection(label: "Code", minutes: 10)])))
    await daemon.service.deliver()
    let start = try #require(try bodies(daemon.http, nowPath).first)
    #expect(start["label"] as? String == "Code")
    #expect(start["startedAt"] as? String == "2027-01-15T08:00:00Z")
    #expect(start["endedAt"] is NSNull)
    #expect(daemon.http.requests(to: uploadPath).isEmpty)

    daemon.fakeClock.advance(by: .seconds(300))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    let end = try #require(try bodies(daemon.http, nowPath).last)
    #expect(end["endedAt"] as? String == "2027-01-15T08:05:00Z")
    let upload = try #require(try bodies(daemon.http, uploadPath).first)
    let section = try #require((upload["sections"] as? [[String: Any]])?.first)
    #expect(section["task"] as? String == "Ship")
    #expect(section["outcome"] as? String == "done")
    #expect((upload["events"] as? [[String: Any]])?.map { $0["type"] as? String } == ["break"])
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: uploadPath).count == 1)
  }

  @Test func offlineQueuesThenRetriesAfterAMinute() async throws {
    let daemon = try await syncing()
    daemon.http.goOffline()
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
    #expect(daemon.http.requests(to: nowPath).count == 1)
    #expect(try daemon.store.loadJournal()?.claims.isEmpty == true)
  }

  @Test func aServerErrorBacksOff() async throws {
    let daemon = try await syncing()
    daemon.http.route(nowPath, status: 503)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: nowPath).count == 1)
    #expect(daemon.log.all.contains { if case .deliveryFailed(let detail) = $0 { detail.contains("503") } else { false } })
  }

  @Test func aRefusedUploadIsDroppedAndLogged() async throws {
    let daemon = try await syncing()
    daemon.http.route(uploadPath, status: 400, body: #"{"error":"invalid pomodoro upload"}"#)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: uploadPath).count == 1)
    #expect(daemon.log.all.contains { if case .journalRefused = $0 { true } else { false } })
  }

  @Test func anotherDevicesTimelineKeepsTheSectionLocal() async throws {
    let daemon = try await syncing()
    daemon.http.route(nowPath, status: 409, body: #"{"error":"not claimed","now":{"state":"break"}}"#)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    #expect(try daemon.store.loadJournal()?.claims.isEmpty == true)
    #expect(await daemon.status()?.phase == .working)
    #expect(daemon.log.all.contains { if case .journalRefused(let why) = $0 { why.contains("another device") } else { false } })
  }

  @Test func tamperAndCallHoldsGoUpAsEvents() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    _ = await daemon.poll(call: .zoom)
    daemon.fakeClock.advance(by: .seconds(60))
    _ = await daemon.poll()
    _ = await daemon.app(.report(.lockEscaped(reason: "test")))
    await daemon.service.deliver()
    let types = try bodies(daemon.http, uploadPath).flatMap { ($0["events"] as? [[String: Any]]) ?? [] }
      .compactMap { $0["type"] as? String }
    #expect(types == ["call-hold", "call-hold-ended", "break", "tamper-lock-escaped"])
    let hold = try #require(try bodies(daemon.http, uploadPath).first?["events"] as? [[String: Any]])
    #expect((hold.first?["detail"] as? String) == "Code. Mic apps: us.zoom.xos")
  }

  @Test func aConflictOnAnUploadIsRetried() async throws {
    let daemon = try await syncing()
    daemon.http.route(uploadPath, status: 409)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    #expect(try daemon.store.loadJournal()?.sections.count == 1)
    daemon.http.route(uploadPath, status: 200)
    daemon.fakeClock.advance(by: DaemonService.journalRetry)
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: uploadPath).count == 2)
    #expect(try daemon.store.loadJournal()?.sections.isEmpty == true)
  }

  @Test func repeatedTamperInABurstGoesUpOnce() async throws {
    let daemon = try await syncing()
    _ = await daemon.app(.report(.lockEscaped(reason: "a")))
    _ = await daemon.app(.report(.lockEscaped(reason: "b")))
    #expect(try daemon.store.loadJournal()?.events.map(\.type) == ["tamper-lock-escaped"])
  }

  @Test(arguments: [
    (CallReading(micInUse: false, cameraInUse: true, micApps: []), "Code. Mic apps: none, camera on"),
    (CallReading(micInUse: true, cameraInUse: false, micApps: nil), "Code. Mic apps: unknown"),
  ])
  func callHoldDetailNamesTheDevices(call: CallReading, detail: String) async throws {
    let daemon = try await syncing()
    _ = await daemon.poll()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    _ = await daemon.poll(call: call)
    #expect(try daemon.store.loadJournal()?.events.first?.detail == detail)
  }

  @Test func aTakeoverNeverClaimsTheAutoStart() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(idleSeconds: 0)
    daemon.service.tick()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: nowPath).isEmpty)
    daemon.fakeClock.advance(by: .seconds(60))
    _ = await daemon.cli(.start(minutes: 20, label: "Real"))
    await daemon.service.deliver()
    let claims = try bodies(daemon.http, nowPath)
    #expect(claims.map { $0["label"] as? String } == ["Real"])
    #expect(claims.first?["startedAt"] as? String == "2027-01-15T08:00:00Z")
  }

  @Test func anUnreplacedAutoStartClaimsAfterTheWindow() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(idleSeconds: 0)
    daemon.service.tick()
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll(idleSeconds: 0)
    await daemon.service.deliver()
    #expect(try bodies(daemon.http, nowPath).map { $0["label"] as? String } == [Plan.untitled])
  }

  @Test func aRestartInANewBootForgetsTheOpenSection() async throws {
    let first = try await syncing()
    _ = await first.cli(.start(minutes: 10, label: "Code"))
    #expect(try first.store.loadJournal()?.open != nil)
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(try second.store.loadJournal()?.open == nil)
    #expect(try second.store.loadJournal()?.claims.count == 1)
  }
}

struct DaemonCalendarTests {
  private let meetingAt9 = #"{"status":"ok","busy":[{"start":"2027-01-15T09:00:00.000Z","end":"2027-01-15T10:00:00.000Z"}]}"#
  private let meetingNow = #"{"status":"ok","busy":[{"start":"2027-01-15T07:30:00.000Z","end":"2027-01-15T08:30:00.000Z"}]}"#

  private func autoStart(_ daemon: Harness) async -> Status? {
    await daemon.service.deliver()
    _ = await daemon.poll(idleSeconds: 0)
    daemon.service.tick()
    return await daemon.status()
  }

  @Test func noAutoStartDuringAnEvent() async throws {
    let daemon = try await syncing(busy: meetingNow)
    #expect(await autoStart(daemon)?.phase == .idle)
    #expect(try #require(daemon.http.requests(to: busyPath).first).url?.query() == "day=2027-01-15")
  }

  @Test func clipsBeforeTheNextEvent() async throws {
    let daemon = try await syncing(busy: #"{"status":"ok","busy":[{"start":"2027-01-15T08:25:00Z","end":"2027-01-15T09:00:00Z"}]}"#)
    #expect(await autoStart(daemon)?.section?.minutes == 20)
  }

  @Test func aFarEventLeavesTheDefault() async throws {
    let daemon = try await syncing(busy: meetingAt9)
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test(arguments: [#"{"status":"not-connected"}"#, #"{"status":"unreachable"}"#, "<html>"])
  func calendarTroubleMeansNoEvent(body: String) async throws {
    let daemon = try await syncing(busy: body)
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test func offlineMeansNoEvent() async throws {
    let daemon = try await syncing()
    daemon.http.goOffline()
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test func busyTimesRefreshEveryFiveMinutes() async throws {
    let daemon = try await syncing()
    await daemon.service.deliver()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: busyPath).count == 1)
    daemon.fakeClock.advance(by: DaemonService.busyRefresh)
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: busyPath).count == 2)
  }

  @Test func aRefusedBusyReadKeepsTheOfflineDefault() async throws {
    let daemon = try await syncing()
    daemon.http.route(busyPath, status: 400, body: #"{"error":"invalid day"}"#)
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test func aFailedRefreshKeepsTodaysEarlierRead() async throws {
    let daemon = try await syncing(busy: meetingNow)
    await daemon.service.deliver()
    daemon.http.goOffline()
    daemon.fakeClock.advance(by: DaemonService.busyRefresh)
    #expect(await autoStart(daemon)?.phase == .idle)
  }
}

struct DaemonCheckInTests {
  @Test func dueOnTheBreakLockOnly() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    #expect(await daemon.status()?.checkInDue == false)
    daemon.fakeClock.advance(by: .seconds(600))
    #expect(await daemon.poll()?.checkInDue == true)
  }

  @Test func refusedWhileWorking() async throws {
    let daemon = try await syncing()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    #expect(await daemon.app(.checkIn(score: 5)) == .failure(.checkInNotDue))
    #expect(await daemon.app(.skipCheckIn) == .failure(.checkInNotDue))
  }

  @Test func notDueWithoutTheJournal() async throws {
    let daemon = try Harness()
    await onBreak(daemon)
    #expect(await daemon.status()?.checkInDue == false)
    #expect(await daemon.app(.checkIn(score: 5)) == .failure(.checkInNotDue))
  }

  @Test func anAnswerPostsWithTheSectionLabel() async throws {
    let daemon = try await syncing()
    await onBreak(daemon, label: "Review")
    guard case .status(let status) = await daemon.app(.checkIn(score: 3)) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.checkInDue == false)
    await daemon.service.deliver()
    let body = try #require(try bodies(daemon.http, checkInPath).first)
    #expect(body["score"] as? Int == 3)
    #expect(body["doing"] as? String == "Review")
    #expect(await daemon.app(.checkIn(score: 3)) == .failure(.checkInNotDue))
  }

  @Test func skippingHidesItWithoutPosting() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    guard case .status(let status) = await daemon.app(.skipCheckIn) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.checkInDue == false)
    #expect(await daemon.app(.skipCheckIn) == .failure(.checkInNotDue))
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: checkInPath).isEmpty)
  }

  @Test(arguments: [0, 9])
  func refusesABadScore(score: Int) async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    #expect(await daemon.app(.checkIn(score: score)) == .failure(.invalidScore(score)))
  }

  @Test func stormCapsPlansAndAutoStart() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    _ = await daemon.app(.checkIn(score: 1))
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll()
    #expect(await daemon.status()?.phase == .idle)
    let long = Plan(task: "T", sections: [PlannedSection(label: "A", minutes: 25), PlannedSection(label: "B", minutes: 40)])
    #expect(await daemon.cli(.plan(long)) == .failure(.invalidPlan(.overStormOrRainCap(index: 1, minutes: 40, cap: 25))))
    // Fixed rules and "not idle" still come first.
    #expect(await daemon.cli(.start(minutes: 60, label: nil)) == .failure(.invalidPlan(.sectionTooLong(index: 0, minutes: 60))))
    _ = await daemon.cli(.changeSetting(name: "stormOrRainCapMinutes", value: 15, password: "holder"))
    await daemon.service.deliver()
    _ = await daemon.poll(idleSeconds: 0)
    daemon.service.tick()
    #expect(await daemon.status()?.section?.minutes == 15)
    // A takeover of the auto-start is held to the cap too.
    #expect(
      await daemon.cli(.start(minutes: 20, label: nil))
        == .failure(.invalidPlan(.overStormOrRainCap(index: 0, minutes: 20, cap: 15))))
  }

  @Test func sunDoesNotCap() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    _ = await daemon.app(.checkIn(score: 8))
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll()
    guard case .status(let status) = await daemon.cli(.start(minutes: 40, label: nil)) else {
      Issue.record("expected the start to pass")
      return
    }
    #expect(status.section?.minutes == 40)
  }
}

struct DaemonContextTests {
  @Test func contextGathersWhatAnAgentNeeds() async throws {
    let daemon = try await syncing(
      busy: #"{"status":"ok","busy":[{"start":"2027-01-15T15:00:00.000Z","end":"2027-01-15T16:00:00.000Z"}]}"#)
    await daemon.service.deliver()
    await onBreak(daemon, label: "Draft")
    _ = await daemon.app(.checkIn(score: 4))
    guard case .context(let context) = await daemon.cli(.context) else {
      Issue.record("expected a context")
      return
    }
    #expect(context.day == "2027-01-15")
    #expect(context.calendar == .ok)
    #expect(context.busy.count == 1)
    #expect(context.checkInZone == .rain)
    #expect(context.maxSectionMinutes == 25)
    #expect(context.calendarGapMinutes == 5)
    #expect(context.status.phase == .onBreak)
    #expect(context.history.map(\.label) == ["Draft"])
    #expect(context.history.first?.outcome == .missed)
    #expect(context.history.first?.actualMinutes == 10)
  }
}

struct DaemonSyncStoreTests {
  @Test func theQueueSurvivesADaemonRestart() async throws {
    let first = try await syncing()
    first.http.goOffline()
    _ = await first.cli(.start(minutes: 10, label: "Code"))
    _ = await first.cli(.done)
    let second = try Harness(store: first.store, clock: first.fakeClock)
    second.http.route(busyPath, status: 200, body: #"{"status":"ok","busy":[]}"#)
    await second.service.deliver()
    #expect(second.http.requests(to: uploadPath).count == 1)
  }
}
