import Foundation

extension DaemonService {
  internal func meetingHoldToday(_ state: State) -> MeetingHoldToday {
    if state.config.meetingPatterns.isEmpty {
      return .off
    }
    return state.timeline.meetingHoldUnused(on: JournalDay.of(host.wallClock)) ? .unused : .used
  }
}
