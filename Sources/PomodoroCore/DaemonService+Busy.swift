import Foundation

extension DaemonService {
  /// Today's busy times from the Journal and the Mac's own Calendar together.
  ///
  /// The app's last read stays after it quits, as the Journal's does after a failed refresh. The Mac's reason comes
  /// first: only the user can turn Calendar access back on, while a Journal outage passes.
  internal func busy(_ state: State) -> BusyTimes {
    let today = JournalDay.of(host.wallClock)
    let local = state.activity?.report.busy ?? .unread
    if !state.config.busyAccounts.isEmpty {
      return busyInAccounts(local, state)
    }
    let journal = state.config.journal == nil ? BusyTimes(day: today, source: .notSetUp) : state.busy
    return local.merged(with: journal, on: today)
  }

  /// The Journal's busy times carry no account, so only the Busy accounts' Mac Calendar events count.
  private func busyInAccounts(_ local: BusyTimes, _ state: State) -> BusyTimes {
    let events = (state.activity?.report.busyEvents ?? []).filter { $0.isIn(accounts: state.config.busyAccounts) }
    let busy = events.map { BusyInterval(start: $0.start, end: $0.end) }
    return BusyTimes(day: local.day, source: local.source, busy: busy)
  }
}
