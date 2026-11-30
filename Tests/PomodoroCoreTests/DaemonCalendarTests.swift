import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonCalendarTests {
  private let meetingAt9 =
    #"{"status":"ok","busy":[{"start":"2027-01-15T09:00:00.000Z","end":"2027-01-15T10:00:00.000Z"}]}"#
  private let meetingNow =
    #"{"status":"ok","busy":[{"start":"2027-01-15T07:30:00.000Z","end":"2027-01-15T08:30:00.000Z"}]}"#

  private func autoStart(_ daemon: Harness) async -> Status? {
    await daemon.service.deliver()
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.service.tick()
    return await daemon.status()
  }

  @Test
  internal func noAutoStartDuringAnEvent() async throws {
    let daemon = try await syncing(busy: meetingNow)
    #expect(await autoStart(daemon)?.phase == .idle)
    #expect(try #require(daemon.http.requests(to: kBusyPath).first).url?.query() == "day=2027-01-15")
  }

  @Test
  internal func clipsBeforeTheNextEvent() async throws {
    let daemon = try await syncing(
      busy: #"{"status":"ok","busy":[{"start":"2027-01-15T08:25:00Z","end":"2027-01-15T09:00:00Z"}]}"#
    )
    #expect(await autoStart(daemon)?.section?.minutes == 20)
  }

  @Test
  internal func aFarEventLeavesTheDefault() async throws {
    let daemon = try await syncing(busy: meetingAt9)
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test(arguments: [#"{"status":"not-connected"}"#, #"{"status":"unreachable"}"#, "<html>"])
  internal func calendarTroubleMeansNoEvent(body: String) async throws {
    let daemon = try await syncing(busy: body)
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test
  internal func offlineMeansNoEvent() async throws {
    let daemon = try await syncing()
    daemon.http.goOffline(true)
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test
  internal func busyTimesRefreshEveryFiveMinutes() async throws {
    let daemon = try await syncing()
    await daemon.service.deliver()
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kBusyPath).count == 1)
    daemon.fakeClock.advance(by: DaemonService.busyRefresh)
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kBusyPath).count == 2)
  }

  @Test
  internal func aRefusedBusyReadKeepsTheOfflineDefault() async throws {
    let daemon = try await syncing()
    daemon.http.route(kBusyPath, status: 400, body: #"{"error":"invalid day"}"#)
    #expect(await autoStart(daemon)?.section?.minutes == 25)
  }

  @Test
  internal func aFailedRefreshKeepsTodaysEarlierRead() async throws {
    let daemon = try await syncing(busy: meetingNow)
    await daemon.service.deliver()
    daemon.http.goOffline(true)
    daemon.fakeClock.advance(by: DaemonService.busyRefresh)
    #expect(await autoStart(daemon)?.phase == .idle)
  }
}
