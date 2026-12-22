import Foundation

extension DaemonService {
  internal func meetingHoldToday(_ state: State, at moment: Moment) -> MeetingHoldToday {
    if state.config.meetingPatterns.isEmpty {
      return .off
    }
    return state.timeline.meetingHoldUnused(on: moment.day) ? .unused : .used
  }
}
