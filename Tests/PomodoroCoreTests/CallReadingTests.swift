import PomodoroCore
import Testing

@Suite
internal struct CallReadingTests {
  @Test(arguments: [
    (CallReading(micInUse: false, cameraInUse: true, micApps: []), true),
    (CallReading(micInUse: false, cameraInUse: false, micApps: ["us.zoom.xos"]), false),
    (CallReading(micInUse: true, cameraInUse: false, micApps: nil), true),
    (CallReading(micInUse: true, cameraInUse: false, micApps: ["com.kitlangton.Hex"]), false),
    (CallReading(micInUse: true, cameraInUse: false, micApps: ["com.electron.wispr-flow", "us.zoom.xos"]), true),
    (CallReading(micInUse: true, cameraInUse: false, micApps: []), false),
  ])
  internal func decidesACall(reading: CallReading, isCall: Bool) {
    #expect(reading.isCall == isCall)
  }

  @Test
  internal func activeMeansInputInTheLastMinute() {
    #expect(Activity(idleSeconds: 59, call: .noCall).isActive)
    #expect(!Activity(idleSeconds: 60, call: .noCall).isActive)
  }

  /// Reads the real devices once; only checks the probes run and return sane values.
  @Test
  internal func systemProbesRead() {
    let activity = SystemActivity.read()
    #expect(activity.idleSeconds >= 0)
    if let apps = activity.call.micApps { #expect(apps.allSatisfy { !$0.isEmpty }) }
  }
}
