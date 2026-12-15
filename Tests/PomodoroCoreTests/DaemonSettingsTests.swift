import Foundation
import PomodoroCore
import Synchronization
import Testing

@Suite
internal struct DaemonSettingsTests {
  /// Every request the settings password guards, each carrying the wrong guess "guess".
  private static let wrongGuesses: [DaemonRequest] = [
    .changeSetting(name: "calendarGapMinutes", value: 6, password: "guess"),
    .setPassword(current: "guess", new: "mine"),
    .setAlerts(AlertConfig(), password: "guess"),
    .authorizeUninstall(password: "guess"),
    .setJournal(nil, password: "guess"),
    .setMeetingPatterns(["Standup"], password: "guess"),
  ]

  private func withPassword() async throws -> Harness {
    let daemon = try Harness()
    #expect(await daemon.cli(.setPassword(current: nil, new: "holder")) == .ok)
    return daemon
  }

  @Test(arguments: wrongGuesses)
  internal func wrongPasswordIsRefusedAndCounted(_ request: DaemonRequest) async throws {
    let daemon = try await withPassword()
    for _ in 1...3 { #expect(await daemon.cli(request) == .failure(.wrongPassword)) }
    #expect(daemon.log.tampers == [.wrongPassword(times: 3)])
  }

  @Test(arguments: [
    DaemonRequest.changeSetting(name: "calendarGapMinutes", value: 6, password: ""),
    .setAlerts(AlertConfig(), password: ""),
    .setMeetingPatterns(["Standup"], password: ""),
  ])
  internal func passwordMustExistFirst(_ request: DaemonRequest) async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(request) == .failure(.passwordNotSet))
  }

  @Test(arguments: [
    DaemonRequest.setPassword(current: nil, new: "holder"),
    .authorizeUninstall(password: ""),
    .setJournal(nil, password: ""),
  ])
  internal func waivedUntilAPasswordIsSet(_ request: DaemonRequest) async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(request) == .ok)
  }

  @Test
  internal func showsTheSettings() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.settings) == .settings(Rules(), meetingPatterns: []))
  }

  @Test
  internal func changeWithTheRightPassword() async throws {
    let daemon = try await withPassword()
    guard
      case .settings(let rules, _) = await daemon.cli(
        .changeSetting(name: "calendarGapMinutes", value: 6, password: "holder")
      )
    else {
      Issue.record("expected settings")
      return
    }
    #expect(rules.calendarGapMinutes == 6)
    #expect(try daemon.store.loadConfig()?.rules.calendarGapMinutes == 6)
    #expect(daemon.log.all.contains(.settingChanged(name: "calendarGapMinutes", value: 6)))
  }

  @Test
  internal func changeWithTheWrongPasswordIsRefused() async throws {
    let daemon = try await withPassword()
    #expect(
      await daemon.cli(.changeSetting(name: "calendarGapMinutes", value: 6, password: "guess"))
        == .failure(.wrongPassword))
    #expect(await daemon.cli(.settings) == .settings(Rules(), meetingPatterns: []))
  }

  @Test
  internal func ruleBreakingChangeIsRefused() async throws {
    let daemon = try await withPassword()
    #expect(
      await daemon.cli(.changeSetting(name: "sectionMinutes", value: 90, password: "holder"))
        == .failure(.invalidSetting(.unknown("sectionMinutes"))))
  }

  @Test
  internal func aRightPasswordResetsTheCount() async throws {
    let daemon = try await withPassword()
    for _ in 1...2 { _ = await daemon.cli(.changeSetting(name: "calendarGapMinutes", value: 6, password: "guess")) }
    _ = await daemon.cli(.changeSetting(name: "calendarGapMinutes", value: 6, password: "holder"))
    _ = await daemon.cli(.changeSetting(name: "calendarGapMinutes", value: 6, password: "guess"))
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test
  internal func passwordIsSetOnce() async throws {
    let daemon = try await withPassword()
    #expect(await daemon.cli(.setPassword(current: nil, new: "mine")) == .failure(.wrongPassword))
    #expect(await daemon.cli(.setPassword(current: "holder", new: "next")) == .ok)
    #expect(try daemon.store.loadConfig()?.password?.matches("next") == true)
    #expect(daemon.log.all.filter { $0 == .passwordSet }.count == 2)
  }

  @Test
  internal func emptyPasswordIsRefused() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.setPassword(current: nil, new: "")) == .failure(.emptyPassword))
  }

  @Test
  internal func settingsApplyFromTheNextSection() async throws {
    let daemon = try await withPassword()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.changeSetting(name: "warningMinutes", value: 7, password: "holder"))
    daemon.fakeClock.advance(by: .seconds(4 * 60))
    #expect(await daemon.status()?.phase == .working)
    _ = await daemon.cli(.done)
    _ = await daemon.app(.setIntention("Next"))
    daemon.fakeClock.advance(by: .seconds(300))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(4 * 60))
    #expect(await daemon.status()?.phase == .warning)
  }
}
