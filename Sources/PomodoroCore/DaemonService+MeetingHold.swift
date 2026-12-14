import Foundation

extension DaemonService {
  /// The Toronto Day when a Held meeting is on now, from the lock app's fresh report; nil when none is.
  internal func heldMeetingDay(_ activity: (report: Activity, at: MonotonicInstant)?, in state: State) -> String? {
    let now = host.wallClock
    let patterns = state.config.meetingPatterns
    guard let activity, activity.report.busyEvents.contains(where: { $0.isHeldMeeting(at: now, patterns: patterns) })
    else {
      return nil
    }
    return JournalDay.of(now)
  }

  internal func meetingHoldToday(_ state: State) -> MeetingHoldToday {
    if state.config.meetingPatterns.isEmpty {
      return .off
    }
    return state.timeline.meetingHoldUnused(on: JournalDay.of(host.wallClock)) ? .unused : .used
  }
}
