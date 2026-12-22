public import Foundation

/// The Day timeline on the Break lock: what it draws, the section open in its editor, and its talk with the daemon.
///
/// Call `show` every tick and `reset` when the lock lifts, and draw `layout` and `open` on each `onChange`. An answer
/// to a request sent before the newest edit is ignored, so it can't undo that edit on screen.
@preconcurrency
@MainActor
public final class DayTimeline {
  /// The pointer events that draw, move and resize sections.
  public enum Pointer: Sendable {
    case drag
    case press
    case release
  }

  /// The section being drawn, moved or edited.
  public struct OpenSection: Equatable, Sendable {
    /// The section with its unsaved times.
    public let section: DaySection
    /// A new section has nothing to delete yet.
    public let isNew: Bool
    /// Why the daemon refused the last save or delete.
    public let refusal: String?
  }

  /// Tall enough to read a short section's label.
  public static let defaultPointsPerHour = 72.0
  /// The daemon re-reads the Journal every few minutes, so twice a minute is often enough.
  private static let refreshInterval = Duration.seconds(refreshSeconds)
  private static let refreshSeconds = 30

  /// Called after `layout` or `open` may have changed.
  public var onChange: (() -> Void)?
  private let daemon: DaemonClient
  private let clock: any MonotonicClock
  private let pointsPerHour: Double
  private var edits = DayEditor()
  private var refusal: String?
  private var shownAt: Date?
  private var upcoming: DayLayout.Upcoming?
  /// When the daemon was last asked for today; nil asks at the next `show`.
  private var askedAt: MonotonicInstant?
  private var editsSent = 0

  /// Where everything is drawn, or nil while no lock shows.
  public var layout: DayLayout? {
    shownAt.map { now in
      DayLayout(sections: edits.shown, upcoming: upcoming, now: now, pointsPerHour: pointsPerHour)
    }
  }

  /// The section being drawn, moved or edited, or nil when the editor is closed.
  public var open: OpenSection? {
    edits.draft.map { OpenSection(section: $0, isNew: edits.isNew, refusal: refusal) }
  }

  /// A timeline with nothing read yet, drawn at `pointsPerHour`.
  public init(daemon: DaemonClient, clock: any MonotonicClock, pointsPerHour: Double = defaultPointsPerHour) {
    self.daemon = daemon
    self.clock = clock
    self.pointsPerHour = pointsPerHour
  }

  /// Shows the day at `now`, with the plan's next Work session after the Break, and reads today again when it's due.
  ///
  /// `breakLeft` is nil on the Start lock, which has no next Work session to stripe. Like every task here, the returned
  /// one ends once the daemon's answer is in; nil means nothing was sent.
  @discardableResult
  public func show(_ daemonView: DaemonView, breakLeft: Duration?, at now: Date) -> Task<Void, Never>? {
    shownAt = now
    upcoming = breakLeft.flatMap { left in
      daemonView.upcoming(breakEndsAt: now.addingTimeInterval(Double(left.components.seconds)))
    }
    onChange?()
    guard askedAt.map({ clock.now - $0 >= Self.refreshInterval }) ?? true else {
      return nil
    }
    askedAt = clock.now
    return Task { [editsSent] in
      let answer = await daemon.send(.today)
      guard isNewest(editsSent), case .today(let sections) = answer else {
        return
      }
      edits.sections = sections
      onChange?()
    }
  }

  /// Follows the pointer at `top` points down the layout; releasing a moved or resized section saves it.
  @discardableResult
  public func pointer(_ phase: Pointer, at top: Double) -> Task<Void, Never>? {
    guard let layout else {
      return nil
    }
    var saving: Task<Void, Never>?
    switch phase {
    case .press:
      refusal = nil
      edits.press(at: top, on: layout)

    case .drag:
      edits.drag(to: top, on: layout)

    case .release:
      guard let release = edits.release(at: top, on: layout) else {
        return nil
      }
      if release.savesNow { saving = send(.saveSection(release.section)) }
    }
    onChange?()
    return saving
  }

  /// Saves the open section with the typed label and task.
  @discardableResult
  public func save(label: String, task: String) -> Task<Void, Never>? {
    edits.save(label: label, task: task).map { send(.saveSection($0)) }
  }

  /// Deletes the open section, unless it's new.
  @discardableResult
  public func delete() -> Task<Void, Never>? {
    edits.delete().map { send(.deleteSection(clientID: $0)) }
  }

  /// Closes the editor and drops the unsaved change.
  public func cancel() {
    edits.cancel()
    refusal = nil
    onChange?()
  }

  /// The lock lifted: the next one starts with nothing open and reads today at once.
  public func reset() {
    askedAt = nil
    shownAt = nil
    cancel()
  }

  private func send(_ edit: DaemonRequest) -> Task<Void, Never> {
    editsSent += 1
    return Task { [editsSent] in
      let answer = await daemon.send(edit)
      guard isNewest(editsSent) else {
        return
      }
      switch answer {
      case .today(let sections):
        edits.saved(sections)
        refusal = nil

      case .failure(let error):
        refusal = error.description

      case .ok, .settings, .context, .status:
        break
      }
      onChange?()
    }
  }

  /// Whether no edit was sent since `sent` of them; if one was, the next `show` reads what the ignored answer held.
  private func isNewest(_ sent: Int) -> Bool {
    guard sent == editsSent else {
      askedAt = nil
      return false
    }
    return true
  }

  deinit {
    // Requests under way keep the timeline until they end.
  }
}
