/// A sleep that lasts until the test ends it.
@MainActor
internal final class HeldSleep {
  private var waiting: CheckedContinuation<Void, Never>?

  internal func sleep() async {
    await withCheckedContinuation { waiting = $0 }
  }

  /// Ends the sleep under way, or the next one when none has begun.
  internal func end() async {
    while waiting == nil {
      await Task.yield()
    }
    waiting?.resume()
    waiting = nil
  }

  deinit {
    // A test ends every sleep it starts.
  }
}
