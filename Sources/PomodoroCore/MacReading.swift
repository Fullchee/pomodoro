/// What the Mac was doing, read once: everything that moves a Timeline on as time passes.
public struct MacReading: Equatable, Sendable {
  /// Sleep shorter than this is read noise between the two mach clocks.
  internal static let minimumSleep = Duration.seconds(1)

  /// When the reading was taken.
  public var now: MonotonicInstant
  /// How long the Mac slept since the last reading, ending now.
  public var slept: Duration
  /// What the mic and camera are doing in the call that is on; nil when none is.
  public var call: CallReading?
  /// The Toronto Day when a Held meeting is on; nil when none is.
  public var heldMeetingDay: String?
  /// When input stopped; nil with no fresh Activity.
  public var idleSince: MonotonicInstant?
  /// When the next calendar event starts; nil when none is known.
  public var nextEventAt: MonotonicInstant?

  /// Whether a call is on.
  internal var inCall: Bool { call != nil }

  /// true when `slept` is a real sleep, not clock noise.
  internal var didSleep: Bool { slept >= Self.minimumSleep }

  /// Creates a reading; the defaults are an awake Mac with no call, meeting, idle time or event.
  public init(
    now: MonotonicInstant,
    slept: Duration = .zero,
    call: CallReading? = nil,
    heldMeetingDay: String? = nil,
    idleSince: MonotonicInstant? = nil,
    nextEventAt: MonotonicInstant? = nil
  ) {
    self.now = now
    self.slept = slept
    self.call = call
    self.heldMeetingDay = heldMeetingDay
    self.idleSince = idleSince
    self.nextEventAt = nextEventAt
  }
}
