# macOS break blocker: research

Research for a personal Swift Pomodoro app that locks the Mac during every break. Gathered 2026-11-29.

Tags: **[unverified]** means no primary source confirmed it. **[test]** means you must confirm it on your own Mac and macOS version.

## TL;DR

- **Keep three processes.** An app in the user session draws the lock. A KeepAlive LaunchAgent relaunches it. A root LaunchDaemon owns the schedule, the clock and the tamper log. A daemon cannot draw UI, so it cannot be the lock itself ([TN2083](https://developer.apple.com/library/archive/technotes/tn2083/_index.html)).
- **Build the lock from borderless windows, not native full screen.** Put one window per screen at `CGShieldingWindowLevel()`. Add kiosk `presentationOptions` and an active `CGEventTap`. Kiosk options only apply while your app is frontmost ([Apple](https://developer.apple.com/documentation/appkit/nsapplication/presentationoptions-swift.property)). So any path that activates another app is an escape. Stretchly users found several of these ([#1805](https://github.com/hovancik/stretchly/issues/1805), [#1552](https://github.com/hovancik/stretchly/issues/1552), [#1806](https://github.com/hovancik/stretchly/issues/1806)).
- **Time breaks with a monotonic clock.** SelfControl compares an end date with the wall clock. Changing the date has ended its blocks for years ([#28](https://github.com/SelfControlApp/selfcontrol/issues/28)). Use `mach_continuous_time`, which keeps counting during sleep ([Apple](https://developer.apple.com/documentation/kernel/1646199-mach_continuous_time)). Treat any gap between wall-clock time and monotonic time as a clock change and log it.
- **Accept that some things always get through.** Holding the power button forces a shutdown ([Apple](https://support.apple.com/en-us/102650)). An admin can unload any launchd job. So the goal is detection: re-lock at the next login, log the event, add a penalty, and tell the person who holds the password.
- **Detect calls at two levels.** At the device level, check "is running somewhere" on every input audio device and camera. At the process level, use CoreAudio process objects to see *which* app holds the mic. That lets you ignore dictation apps, the false positive Stretchly maintainers raised ([#969](https://github.com/hovancik/stretchly/issues/969), [#1891](https://github.com/hovancik/stretchly/issues/1891)). Cap the delay, then lock anyway.
- **Count idle time as a break.** Stretchly, BreakTimer and Pandan all reset or pause on idle ([Stretchly README](https://github.com/hovancik/stretchly#readme), [BreakTimer](https://github.com/tom-james-watson/breaktimer-app), [Pandan](https://sindresorhus.com/pandan)). Use `CGEventSource.secondsSinceLastEventType`. Never count idle time while a call is active.
- **Make the warning gentle and the lock firm.** LookAway warns 1 minute ahead, then shows a short countdown next to the cursor ([LookAway blog](https://lookaway.com/blog/2025/04/07/how-i-made-break-reminders-less-annoying)). Your 5-minute warning should escalate the same way, ending with a final 10-second countdown.
- **Plan for macOS updates breaking the lock.** Run a self-test on every launch and after every OS update. If the lock can't cover every screen, log it and alert the password holder. Never fail silently.

## 1. Existing apps

### How each app enforces breaks

| App | Enforcement | Escape options | Source |
|---|---|---|---|
| **Stretchly** (open source, Electron) | Full-screen break windows on all screens. On macOS it uses kiosk full screen plus always-on-top at `pop-up-menu` level. | Postpone once, then skip after a delay (`Cmd+X`). **Strict mode** removes both. | [README](https://github.com/hovancik/stretchly#readme), [main.js](https://github.com/hovancik/stretchly/blob/trunk/app/main.js) |
| **Time Out** (Dejal) | Break screen with floating controls. Main-app breaks work across Spaces and over full-screen apps. | Postpone, skip and "end early" buttons. Paid options hide the buttons, add a delay before they work, cap how often they're used, and hide Pause/Disable/Quit. | [Break Controls](https://dejal.com/help/timeout/en/controls.html), [Advanced](https://dejal.com/help/timeout/en/advanced.html) |
| **LookAway** | "Rest mode" overlay. Defers breaks during calls, screen sharing, video and fullscreen games. | Skip anytime, skip after a delay, or "lock breaks". v1.5 can hide the skip button. Press Esc twice to skip. | [Setapp](https://setapp.com/apps/lookaway), [changelog](https://mac.softpedia.com/progChangelog/LookAway-Changelog-143376.html), [blog](https://lookaway.com/blog/2025/04/07/how-i-made-break-reminders-less-annoying) |
| **Pandan** (Sindre Sorhus) | None. It shows active-use time in the menu bar and can remind you. | Not applicable: it never locks. | [sindresorhus.com/pandan](https://sindresorhus.com/pandan) |
| **BreakTimer** (open source, Electron) | Notification or full-screen break window. Restarts the countdown when you are idle. | Skip and snooze. Users ask for daily skip limits. | [README](https://github.com/tom-james-watson/breaktimer-app), [#259](https://github.com/tom-james-watson/breaktimer-app/issues/259) |
| **Cold Turkey Blocker** | Blocks sites and apps. **Frozen Turkey** "lock[s], log[s] off or shutdown[s] your computer" for a set time. Has Pomodoro break mode. | Lock types: timer, random text, time range, password, restart. "Block time changes" blocks System Settings. "Block task manager" blocks Activity Monitor. Locked blocks also block the uninstaller. | [User guide](https://getcoldturkey.com/support/user-guide/), [home page](https://getcoldturkey.com/) |
| **SelfControl** (open source) | Root daemon writes `pf` firewall rules and `/etc/hosts` entries. The block survives restart and deleting the app. | None in the app. Changing the clock ends the block ([#28](https://github.com/SelfControlApp/selfcontrol/issues/28), [#839](https://github.com/SelfControlApp/selfcontrol/issues/839)). A separate "SelfControl Killer" app exists for emergencies. | [README](https://github.com/SelfControlApp/selfcontrol#readme), [source](https://github.com/SelfControlApp/selfcontrol) |
| **ForceBreak**, **Sane Break**, **RestLock Timer** | Full-screen overlays. ForceBreak adds a forced wait before you can skip. RestLock "locks you into a rest screen". | Varies. Not reviewed in depth. | [ForceBreak](https://apps.apple.com/app/forcebreak/id6758971359), [Sane Break](https://apps.apple.com/app/id6740942634), [RestLock](https://apps.apple.com/app/id6770569966) |

### What users say

| Theme | Evidence |
|---|---|
| **Breaks at the wrong moment drive people to quit the app** | "Always seems to pop up and take over the screen at the worst possible times" (Time Out user). Users "click it away" reflexively ([HN thread](https://hn.svelte.dev/item/48659483)). |
| **Easy skipping leads to cheating** | "If I have them enabled I cheat and don't actually take the stretch breaks I need" ([BreakTimer #259](https://github.com/tom-james-watson/breaktimer-app/issues/259)). Stretchly's [#1907](https://github.com/hovancik/stretchly/issues/1907) reporter tested five Windows apps looking for one "genuinely difficult to bypass". |
| **No-skip apps lock people out of calls** | The same BreakTimer user must disable the app before every Zoom call ([#259](https://github.com/tom-james-watson/breaktimer-app/issues/259)). Stretchly's camera/mic request has 33 comments ([#969](https://github.com/hovancik/stretchly/issues/969)). |
| **Strict modes leak through OS features** | Text on the break screen → force-click → Look Up → Dictionary opens ([#1805](https://github.com/hovancik/stretchly/issues/1805)). Minimising the window ([#1552](https://github.com/hovancik/stretchly/issues/1552)). Full-screen break drops out of its Space on macOS 26 ([#1806](https://github.com/hovancik/stretchly/issues/1806)). Tray icon reopens the app ([#1907](https://github.com/hovancik/stretchly/issues/1907)). |
| **Locking the screen is ambiguous** | Stretchly resets the break when the Mac locks and unlocks. One user calls this a bug, another says locking means "I've stepped away" ([#1687](https://github.com/hovancik/stretchly/issues/1687)). |
| **Hard blockers trade escape for "permablocks"** | SelfControl's maintainer refuses to "keep blocking if we don't know what's going on". Network time checks fail too often ([#28](https://github.com/SelfControlApp/selfcontrol/issues/28)). Its tamper flag was turned off after false positives (`SCDaemonBlockMethods.m`, [#621](https://github.com/SelfControlApp/selfcontrol/issues/621)). |

### Why most break apps include a skip button

- **Autonomy.** LookAway's author says a forced break makes "the app feel like a dictator" ([blog](https://lookaway.com/blog/2025/04/07/how-i-made-break-reminders-less-annoying)).
- **Real exceptions.** Calls, demos and deadlines. Apps without call detection need a skip button, or users uninstall the app.
- **Middle ground.** Most apps add friction instead of removing the skip: delays (Time Out, ForceBreak), caps (Time Out), warnings after repeated skips (LookAway 1.4.6), or a vignette that grows with each skip (Stretchly `breakHealthMode`, [README](https://github.com/hovancik/stretchly#break-health-mode)).
- **For this app.** The settings password plays the role of the skip, but at a slower pace. Call detection removes the most common reason to skip.

Reddit could not be fetched by the research tools. Reddit sentiment is **[unverified]**.

## 2. An un-escapable full-screen lock

### Building blocks

| Piece | What it does | Limits | Source |
|---|---|---|---|
| `NSApp.presentationOptions` | `hideDock`, `hideMenuBar`, `disableProcessSwitching` (Cmd+Tab and Exposé), `disableForceQuit` (Cmd+Opt+Esc), `disableSessionTermination` (power-key panel, Restart/Shut Down/Log Out), `disableAppleMenu`, `disableHideApplication`. | Apply **only while the app is active**. The disable flags need `hideDock` or `autoHideDock`. An invalid mix throws an exception. | [Options](https://developer.apple.com/documentation/appkit/nsapplication/presentationoptions-swift.struct), [property](https://developer.apple.com/documentation/appkit/nsapplication/presentationoptions-swift.property), [Kiosk Mode technote](https://developer.apple.com/library/archive/technotes/KioskMode/Introduction/Introduction.html) |
| `disableScreenCornerInteractions` | Disables hot corners while frontmost. | Newer option. Its macOS version is **[unverified]**. | [Apple](https://developer.apple.com/documentation/appkit/nsapplication/presentationoptions-swift.struct) |
| `CGShieldingWindowLevel()` | The level of the shield over a captured display. It sits above normal app windows. | Apple says putting windows over a captured display "is not recommended" because of GPU interactions. Not capturing the display avoids that case. | [Apple](https://developer.apple.com/documentation/coregraphics/cgshieldingwindowlevel()) |
| `NSWindow.CollectionBehavior` | `.canJoinAllSpaces` puts the window in every Space. Add `.stationary` and `.fullScreenAuxiliary`. | Stretchly found a native full-screen window "owns its own Space". Adding `canJoinAllSpaces` "would eject it". | [Apple](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallspaces), [Stretchly main.js](https://github.com/hovancik/stretchly/blob/trunk/app/main.js) |
| `CGEvent.tapCreate` (active filter) | Drops keys and shortcuts before apps see them. | Needs Accessibility to see key events, unless it runs as root. Only root can tap at the HID level. Listen-only taps need Input Monitoring (`CGRequestListenEventAccess`). | [tapCreate](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate(tap:place:options:eventsofinterest:callback:userinfo:)), [CGEventTapOptions](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions), [CGRequestListenEventAccess](https://developer.apple.com/documentation/coregraphics/cgrequestlisteneventaccess()) |
| Screen and Space notifications | Rebuild windows when displays change. Re-activate when the app loses focus. | You must handle new monitors, sleep and wake, and lid open or close. | [sessionDidResignActive](https://developer.apple.com/documentation/appkit/nsworkspace/sessiondidresignactivenotification) |

### What still gets through

| Path | Blockable? | Notes |
|---|---|---|
| **Cmd+Opt+Esc** (Force Quit) | Yes | `disableForceQuit`, while frontmost ([technote](https://developer.apple.com/library/archive/technotes/KioskMode/Introduction/Introduction.html)). |
| **Cmd+Tab, Mission Control, Exposé** | Mostly | `disableProcessSwitching`. Hot corners need `disableScreenCornerInteractions`. A Stretchly user escaped strict mode through a Mission Control hot corner **[unverified: only a mirror of the issue was found]**. |
| **Ctrl+Cmd+Q** (lock screen), **Touch ID button** (locks screen) | **[test]** | Both lock the screen ([Apple shortcuts](https://support.apple.com/en-us/102650)). The OS may handle these before an event tap sees them. Treat lock as "away": keep the break timer running. |
| **Power button press** (shutdown panel) | Yes | `disableSessionTermination`. |
| **Power button hold** | **No** | Forced power-off is in hardware ([Apple](https://support.apple.com/en-us/102650)). Handle it at the next boot. |
| **Shift+Cmd+Q, Opt+Shift+Cmd+Q** (log out) | Likely | Apple-menu shortcuts. `disableAppleMenu` plus the event tap should cover them **[test]**. |
| **Fast user switching** (menu bar, Control Center, login window) | **[test]** | The menu bar is hidden, but the login-window path may remain. Detect it with `sessionDidResignActiveNotification` and log it. Simplest fix: turn fast user switching off. |
| **SSH or Screen Sharing from another device** | No | Another device can `sudo launchctl bootout` or `kill` the processes. Detect the gap, then log and re-lock. Turning off Remote Login removes the easy path. |
| **OS UI that activates another app** | Partly | Look Up / Dictionary, Notification Center, Spotlight, Siri, Accessibility shortcuts. Avoid selectable text. Re-activate on `didResignActive`. Drop the shortcuts in the tap. |
| **Safe Mode boot** | No | Third-party startup items do not load **[unverified for SMAppService daemons]**. Log the gap when the daemon next runs. |

### How existing apps do it

- **Stretchly.** Uses Electron `setKiosk(true)` (native full screen plus kiosk options on macOS) and `setAlwaysOnTop(true, 'pop-up-menu')` on every display. It skips `setVisibleOnAllWorkspaces` in kiosk mode because of the Space conflict ([main.js](https://github.com/hovancik/stretchly/blob/trunk/app/main.js)). It has no event tap and no helper. Every bypass in its tracker uses an OS feature that changes the frontmost app.
- **Time Out.** Offers "Disable switching apps", aimed at people who shut down to dodge a break ([Advanced](https://dejal.com/help/timeout/en/advanced.html)). How it works inside is **[unverified]**: it is closed source.
- **Cold Turkey Frozen Turkey.** Locks, logs off or shuts down the account for the chosen time ([user guide](https://getcoldturkey.com/support/user-guide/)). How the macOS version keeps you out is **[unverified]**. One AlternativeTo user said it logged out only the admin account, not the others ([AlternativeTo](https://alternativeto.net/software/cold-turkey/about)).

### Prototype result (2026-11-29, macOS 27.2.1, one screen)

A borderless window at `CGShieldingWindowLevel()`, kiosk options and an active session event tap held for a full 60-second run. Nothing took the front. Blocked: Cmd+Tab, Cmd+Q/W/H/M, Cmd+Opt+Esc, Ctrl+Cmd+Q, the Touch ID button, Shift+Cmd+Q, Spotlight, the Mission Control and Launchpad keys, hot corners, trackpad swipes, Notification Center, fast user switching and a power button tap. This settles the **[test]** rows above for this Mac. Still open: power button hold and SSH, which no app can block, plus multiple screens.

The probe dropped every system-defined event, including volume. The real app should allow volume and brightness keys. Code, run log and verdict: branch `prototype/lock-probe`.

## 3. Privileged helper

### Options

| Mechanism | Runs as | Can draw UI? | Approval | Source |
|---|---|---|---|---|
| `SMAppService.mainApp` (login item) | User | Yes | Login Items list | [Apple](https://developer.apple.com/documentation/servicemanagement/smappservice) |
| `SMAppService.agent(plistName:)` | User, Aqua session | Yes | Starts at once. Bootstraps at each login. | [register()](https://developer.apple.com/documentation/servicemanagement/smappservice/register()) |
| `SMAppService.daemon(plistName:)` | Root | **No** | Needs admin approval in System Settings, then bootstraps every boot. Plist goes in `Contents/Library/LaunchDaemons`. | [register()](https://developer.apple.com/documentation/servicemanagement/smappservice/register()), [daemon(plistName:)](https://developer.apple.com/documentation/servicemanagement/smappservice/daemon(plistname:)) |
| Pre-login agent | Root, login window | Yes, at the login window | Hard to get right. Apple points to the `PreLoginAgents` sample. | [TN2083](https://developer.apple.com/library/archive/technotes/tn2083/_index.html) |

- **KeepAlive.** `KeepAlive=true` tells launchd "to unconditionally keep the job alive". Jobs that exit often get throttled. By default launchd starts a job at most once every 10 seconds (`ThrottleInterval`) ([`man launchd.plist`](https://keith.github.io/xcode-man-pages/launchd.plist.5.html)). So `kill -9` costs only ~10 seconds of lock. The daemon should log every restart.
- **Signed plists.** SMAppService plists live inside the signed bundle, which "neither the system nor a third party can modify without breaking the code signature" ([Apple sample](https://developer.apple.com/documentation/servicemanagement/updating-your-app-package-installer-to-use-the-new-service-management-api)).
- **SelfControl** still uses the older `SMJobBless` with `KeepAlive` and `RunAtLoad` ([plist](https://github.com/SelfControlApp/selfcontrol/blob/master/Daemon/org.eyebeam.selfcontrold.plist), `Common/SCXPCClient.m`). Its daemon exits after 2 minutes with no block (`INACTIVITY_LIMIT_SECS`, `Daemon/SCDaemon.m`).

### What an admin can still do

| Bypass | Detectable afterwards? |
|---|---|
| Turn the app off in System Settings > General > Login Items & Extensions ([Apple](https://support.apple.com/guide/mac-help/mtusr003/mac)) | Yes. Check `SMAppService.status` at launch. The daemon notices the missing agent heartbeat. |
| `sudo launchctl bootout system/<label>` or `kill` | Yes, as a heartbeat gap at the next start. |
| `sudo sfltool resetbtm` (resets all login and background items) ([Apple](https://developer.apple.com/documentation/servicemanagement/updating-your-app-package-installer-to-use-the-new-service-management-api)) | Yes, once the app runs again. |
| Delete the app bundle | Only if something outside the bundle survives. Keep a root-owned state file and log outside the bundle. Their presence without the app is the evidence. |
| Edit or delete root-owned state | Edits can be caught with a hash chain. Deleting everything cannot be caught locally. Send each log entry off the device (see §5). |
| Boot into Recovery, Safe Mode or another account | No local defence. Log the gap. |

## 4. Mic and camera in use

| API | Scope | Notes | Source |
|---|---|---|---|
| `kAudioDevicePropertyDeviceIsRunningSomewhere` | Per audio device | "1 means that the AudioDevice is running in at least one process". Check input devices only, or speakers playing music will count. | [Apple](https://developer.apple.com/documentation/coreaudio/kaudiodevicepropertydeviceisrunningsomewhere), SDK `AudioHardware.h` |
| `kCMIODevicePropertyDeviceIsRunningSomewhere` | Per camera | macOS 10.12+. Covers virtual cameras too. | [Apple](https://developer.apple.com/documentation/coremediaio/kcmiodevicepropertydeviceisrunningsomewhere) |
| `AVCaptureDevice.isInUseByAnotherApplication` | Per device, observable with KVO | Higher-level option for cameras and mics. | [Apple](https://developer.apple.com/documentation/avfoundation/avcapturedevice/isinusebyanotherapplication) |
| `kAudioHardwarePropertyProcessObjectList` + `kAudioProcessPropertyIsRunningInput`, `kAudioProcessPropertyBundleID`, `kAudioProcessPropertyPID` | **Per process** | Shows *which app* is recording. Lets you allowlist or ignore apps. Introduced with Core Audio taps, likely macOS 14+ **[unverified version]**. | [ProcessObjectList](https://developer.apple.com/documentation/coreaudio/kaudiohardwarepropertyprocessobjectlist), [IsRunningInput](https://developer.apple.com/documentation/coreaudio/kaudioprocesspropertyisrunninginput) |

### False positives and negatives

- **Dictation and voice apps** (Hex, Wispr Flow, Superwhisper, macOS Dictation, Siri) open the mic briefly. Some keep it open. The Stretchly maintainers name dictation as the main false positive ([#969](https://github.com/hovancik/stretchly/issues/969), [#1891](https://github.com/hovancik/stretchly/issues/1891)). **Fix:** use the per-process list and ignore known bundle IDs. Also require the mic to be busy for N seconds in a row.
- **Apps that hold the device open while idle** (DAWs, OBS, browser tabs that granted mic access) **[unverified, commonly reported]**. **Fix:** per-process allowlist, and a maximum delay.
- **Listening without talking.** A webinar with your mic off may not open any input device. Pandan has the same blind spot for idle detection ([FAQ](https://sindresorhus.com/pandan)). Accept this, or add a manual "I'm in a call" button that also counts toward the cap.
- **Your own app.** Never open the mic or camera yourself. You only read device state.
- **After the call.** LookAway adds a short buffer after long calls ([blog](https://lookaway.com/blog/2025/04/07/how-i-made-break-reminders-less-annoying)). Use a 2-minute buffer, then the final warning.

## 5. Anti-tamper approaches

### SelfControl (read from source)

- **Root daemon checks every second** (`checkupTimer`, `Daemon/SCDaemon.m`). Every 15 seconds it re-checks that the block is still in place and re-applies it if removed (`checkBlockIntegrity`, `Daemon/SCDaemonBlockMethods.m`).
- **Settings in a root-owned file** under `/usr/local/etc/`, with permissions set on write (`Common/SCSettings.m`).
- **Wall-clock end time.** It checks `[BlockEndDate timeIntervalSinceNow] > 0` (`Common/Utility/SCBlockUtilities.m`). So moving the clock forward ends the block ([#28](https://github.com/SelfControlApp/selfcontrol/issues/28), open since 2011). The maintainer chose not to fix it: blocking on uncertain time causes "permablocks".
- **Missing block state counts as tampering, but releases.** If the settings vanish, it removes the block ("tampering suspected") rather than locking forever. Its "TamperingDetected" penalty flag is commented out after false positives ([#621](https://github.com/SelfControlApp/selfcontrol/issues/621)).
- **Lesson.** Fail-open is safer than a permanent lock, but it rewards tampering. Your design fails open *and* adds a penalty, which avoids both problems.

### Cold Turkey

- "Block time changes" works by blocking System Settings when you try to change the time. "Block task manager" blocks Activity Monitor ([user guide](https://getcoldturkey.com/support/user-guide/)).
- Locked blocks make the uninstaller fail. "Block the installer" also stops reinstalls and updates (same source).
- These block the GUI path only. `sudo date` or `sudo systemsetup -setdatetime` from Terminal is not covered **[unverified]**.

### Clock-change detection

1. Save a pair at the start of each work and break period: wall time and `mach_continuous_time()` (or `clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)`) ([Apple](https://developer.apple.com/documentation/kernel/1646199-mach_continuous_time)).
2. Measure all time left in monotonic time. The wall clock is for display only.
3. Listen for `NSSystemClockDidChange` ([Apple](https://developer.apple.com/documentation/foundation/nsnotification/name-swift.struct/nssystemclockdidchange)). On each one, compare the wall-time change with the monotonic change. Log anything beyond normal NTP drift (for example over 60 seconds).
4. Monotonic time resets at reboot. Across a reboot, keep the *remaining* break seconds, not an end date.

### Uninstall protection

- **Hard to prevent, easy to detect.** Keep the daemon's state and log outside the app bundle. If the state exists but the app is gone, someone removed the app.
- **Endpoint Security** can block file deletes and process signals. It needs an Apple-granted entitlement and a System Extension ([Apple](https://developer.apple.com/documentation/endpointsecurity)). That is too much for a personal app. An admin can also turn it off.
- **Tell the password holder.** A notification the user cannot delete is the strongest deterrent. Examples: an email, a push via ntfy.sh, or an append to a shared note. Send one on every tamper event and on any heartbeat gap longer than X hours.

## 6. Idle detection

- **API.** `CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: kCGAnyInputEventType)` returns seconds since the last keyboard, mouse or tablet input ([Apple](https://developer.apple.com/documentation/coregraphics/cgeventsource/secondssincelasteventtype(_:eventtype:))). It needs no permission **[test]**.
- **Prior art.** Stretchly pauses after 5 minutes idle ([README](https://github.com/hovancik/stretchly#readme)). BreakTimer restarts the countdown when you are idle ([README](https://github.com/tom-james-watson/breaktimer-app)). Pandan ends a session after 10 minutes idle by default ([site](https://sindresorhus.com/pandan)).
- **Rule.** If idle time reaches the break length, count it as a completed break. Reset the work timer and cancel any pending warning.
- **Watch for:**
  - Reading or watching video counts as idle. That's acceptable: it's a break from typing, but not from the screen.
  - Calls look idle. Never count idle time while the mic or camera is busy.
  - A mouse jiggler or synthetic events defeat idle detection. Low risk here, because idle time only shortens the work period, never the lock.
  - Screen lock and sleep: count the time as idle. That also answers Stretchly's [#1687](https://github.com/hovancik/stretchly/issues/1687) for this app.

## 7. Design lessons for this app

| Risk | Lesson |
|---|---|
| **Frontmost-app escapes** | Every Stretchly bypass changed the frontmost app. Watch `NSApplication.didResignActiveNotification` and re-activate at once. Count each one as a "focus escape" in the log. |
| **No selectable or clickable content** | No text selection, links or system menus on the lock screen ([#1805](https://github.com/hovancik/stretchly/issues/1805)). |
| **macOS updates** | Full-screen Spaces behaviour changed in macOS 26 ([#1806](https://github.com/hovancik/stretchly/issues/1806)). Self-test after each OS update: open a 3-second test lock and check `currentSystemPresentationOptions`, window frames and key status. Alert the password holder if anything fails. |
| **Accessibility** | The lock must work with VoiceOver, Reduce Motion and high-contrast settings. Don't block the volume keys, or the accessibility shortcut (Cmd+Opt+F5) **[test which keys the tap must allow]**. Show the time left as large text. |
| **Emergencies** | No in-app escape, by design. The real escapes are holding the power button and a phone. Show on the lock screen: "Emergency: hold the power button. This is logged." That keeps the escape costly but known. |
| **Data loss** | The 5-minute warning is when work gets saved. Escalate: 5 min (notification), 1 min (banner), 10 s (countdown next to the cursor, as in LookAway). Never lock with an unsaved file dialog on screen **[unverified whether this can be detected; at minimum, warn]**. |
| **Calls that run long** | Cap the delay (for example 45 minutes). Then give a 60-second warning in a corner and lock. Log it. |
| **Permablock** | Make sure no state can lock forever. Cap each break (for example base + penalty ≤ 30 min). If the state is corrupt, run one normal break and log it. SelfControl's history shows the cost of getting this wrong ([#28](https://github.com/SelfControlApp/selfcontrol/issues/28)). |
| **Lock-screen ambiguity** | A locked or asleep Mac counts as break time. Reboots and power-offs do not: the remaining break resumes at the next login, plus a penalty. |
| **Settings password** | Store only a salted hash, in a root-owned file. Only the daemon checks it. It must never end an active break (the decided requirement). |

## Recommended architecture

```
┌──────────────────────── user session (Aqua) ────────────────────────┐
│  BreakApp.app (LSUIElement)                                          │
│   • menu bar UI, warnings, settings (password-gated)                 │
│   • LockController: one borderless NSWindow per NSScreen             │
│       level = CGShieldingWindowLevel(), canJoinAllSpaces+stationary  │
│       presentationOptions = hideDock|hideMenuBar|disableForceQuit|   │
│         disableProcessSwitching|disableSessionTermination|           │
│         disableAppleMenu|disableHideApplication|                     │
│         disableScreenCornerInteractions                              │
│       active CGEventTap (Accessibility) drops shortcuts              │
│       re-activates on didResignActive; rebuilds on screen change     │
│   • CallMonitor: CoreAudio + CMIO "running somewhere",               │
│       per-process list to ignore dictation bundle IDs                │
│   • IdleMonitor: CGEventSource.secondsSinceLastEventType             │
│  Registered via SMAppService.agent, KeepAlive=true                   │
└───────────────▲──────────────────────────────────────────────────────┘
                │ XPC (heartbeat every 5 s, state, commands)
┌───────────────┴──────────── system (root) ──────────────────────────┐
│  breakd (SMAppService.daemon, KeepAlive=true)                        │
│   • source of truth for schedule: work/break remaining, monotonic    │
│   • state + settings hash in /Library/Application Support/<app>/     │
│   • tamper log: append-only, hash-chained; forwards to password      │
│     holder (email/ntfy) on each event                                │
│   • detects: agent heartbeat gaps, clock jumps, reboots mid-break,   │
│     missing app bundle, focus escapes reported by the app            │
│   • penalty: next break += f(events)                                 │
└──────────────────────────────────────────────────────────────────────┘
```

### Flow

1. **Work period.** The daemon counts down in monotonic time. The app shows the time left.
2. **T−5 min.** The daemon tells the app to warn. The app escalates at T−1 min and T−10 s.
3. **At T.** The app asks CallMonitor first. If a call is active, it waits, up to the cap. Then the daemon sets `breakActive` and the app locks.
4. **During the break.** The app sends heartbeats. The daemon logs a missed heartbeat and launchd restarts the app. On relaunch, the app reads `breakActive` and locks at once.
5. **Sleep or screen lock during a break.** That time counts as break time, because `mach_continuous_time` keeps running during sleep.
6. **Reboot or forced power-off during a break.** The daemon starts at boot and finds `breakActive` with seconds left. It logs `reboot_during_break` and adds the penalty. The app locks right after login. A pre-login lock is possible ([TN2083](https://developer.apple.com/library/archive/technotes/tn2083/_index.html)) but not worth the effort at first.
7. **Idle during work.** Idle time ≥ break length, with no call active, counts as a break taken.
8. **Settings change.** Each change needs the password, checked by the daemon. Each change is logged. Disabling or uninstalling also needs the password. Uninstalling runs `unregister()` on both services ([Apple](https://developer.apple.com/documentation/servicemanagement/smappservice/unregister())).

### Build order

1. Lock window plus presentation options plus Space and screen handling. Then try to break out of it by hand, using every path in §2.
2. Daemon and agent with XPC and heartbeat. Kill-and-relaunch tests.
3. Monotonic timing, clock-change detection, reboot recovery.
4. Call and idle monitors.
5. Tamper log, penalty, off-device alerts, settings password.
6. OS-update self-test.
