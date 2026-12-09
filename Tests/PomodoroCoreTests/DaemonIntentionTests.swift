import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonIntentionTests {
  @Test
  internal func theLockHoldsUntilAnIntentionThenTheNextSessionUsesIt() async throws {
    let daemon = try Harness()
    await onBreak(daemon)
    daemon.fakeClock.advance(by: .seconds(30 * 60))
    #expect(await daemon.poll(.quiet)?.phase == .onBreak)
    #expect(await daemon.status()?.intentionDue == true)
    guard case .status(let status) = await daemon.app(.setIntention("Write the tests")) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.phase == .idle)
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.service.tick()
    #expect(await daemon.status()?.section?.label == "Write the tests")
  }

  @Test
  internal func anEmptyIntentionIsRefused() async throws {
    let daemon = try Harness()
    await onBreak(daemon)
    #expect(await daemon.app(.setIntention("  ")) == .failure(.emptyIntention))
  }

  @Test
  internal func theReviewIsAnsweredOnce() async throws {
    let daemon = try Harness()
    await onBreak(daemon)
    guard case .status(let status) = await daemon.app(.review(.yes)) else {
      Issue.record("expected a status")
      return
    }
    #expect(!status.reviewDue)
    #expect(await daemon.app(.review(.no)) == .failure(.reviewNotDue))
  }

  @Test
  internal func theLockExtendsTheBreak() async throws {
    let daemon = try Harness()
    #expect(await daemon.app(.extendBreak) == .failure(.notOnBreak))
    await onBreak(daemon)
    guard case .status(let status) = await daemon.app(.extendBreak) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.remainingSeconds == 10 * 60)
  }

  @Test
  internal func anUntitledSectionIsNotReviewed() async throws {
    let daemon = try Harness()
    await onBreak(daemon, label: Plan.untitled)
    #expect(await daemon.status()?.reviewDue == false)
    #expect(await daemon.app(.review(.yes)) == .failure(.reviewNotDue))
  }

  @Test
  internal func intentionsAndReviewsGoToTheJournal() async throws {
    let daemon = try await syncing()
    await onBreak(daemon, label: "Code")
    _ = await daemon.app(.review(.partly))
    _ = await daemon.app(.setIntention("Docs"))
    await daemon.service.deliver()
    let events = try bodies(daemon.http, kUploadPath).flatMap { ($0["events"] as? [[String: Any]]) ?? [] }
    let logged = events.map { "\($0["type"] as? String ?? ""): \($0["detail"] as? String ?? "")" }
    #expect(logged.contains("review: partly: Code"))
    #expect(logged.contains("intention: Docs"))
  }

  @Test
  internal func aRenamedSectionUploadsUnderItsNewLabel() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.app(.setIntention("Refactor the parser"))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    let sections = try bodies(daemon.http, kUploadPath).flatMap { ($0["sections"] as? [[String: Any]]) ?? [] }
    #expect(sections.map { $0["label"] as? String } == ["Refactor the parser"])
  }

  @Test
  internal func anIdleIntentionNamesTheUploadedTask() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(.quiet)
    _ = await daemon.app(.setIntention("Inbox zero"))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    let sections = try bodies(daemon.http, kUploadPath).flatMap { ($0["sections"] as? [[String: Any]]) ?? [] }
    #expect(sections.map { $0["task"] as? String } == ["Inbox zero"])
  }

  @Test
  internal func idleIntentionSurvivesTheRulesReset() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.setIntention("Inbox zero"))
    _ = await daemon.cli(.start(minutes: 10, label: nil))
    #expect(await daemon.status()?.section?.label == "Inbox zero")
  }
}
