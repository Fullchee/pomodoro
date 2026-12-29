# Pomodoro lock: spec and build plan

Builds the [confirmed intent](../intent/pomodoro-lock.md). Background: [research](../research/macos-break-blocker.md). Written 2026-11-29.

## Components

| Component | Repo | Runs as | Owns |
|---|---|---|---|
| **Lock app** (`Pomodoro.app`) | pomodoro | Me, in the login session | Menu-bar timer, warnings, lock windows, Check-in picker, settings UI |
| **Relauncher** | pomodoro | Me, root-owned LaunchAgent plist in `/Library/LaunchAgents`, KeepAlive | Restarting the lock app when it dies |
| **Daemon** (`pomodorod`) | pomodoro | root, LaunchDaemon plist in `/Library/LaunchDaemons` | Timeline, rules, tamper log, settings password hash, uploads, alerts |
| **CLI** (`pomo`) | pomodoro | Me | Agent and terminal entry point; talks to the daemon |
| **Worker routes** | journal | Cloudflare Worker | Storage in D1, calendar busy times, shared timeline for the phone |
| **Dashboard and Target measure** | journal | Expo web and Android | Stats |
| **Orca blocker** | journal | Android Accessibility service | Blocking Orca during breaks, auto-start on the phone |

The daemon is the only writer of the timeline. The app and the CLI send it requests over XPC (a Mach service the daemon registers) and render what it returns. The daemon can't draw UI, so a lock with no app running counts as tampering (trigger 1).

## Rules

All of these are constants in one Swift file, `Rules.swift`. Constants marked **fixed** have no setting. The rest are settings behind the password.

| Rule | Value | Kind |
|---|---|---|
| Section length | 10–45 min, except through extensions | **fixed** |
| Extension | +30 min, 3 per Journal Day | **fixed** |
| Work day | Monday to Friday, 9:00–17:00 Toronto; extensions only then | setting (hours) |
| Break length | 5 min after up to 25 min of work, 10 after up to 45, 15 after an extension or more than 45; the lock's button adds 5 min, and only an extension ends it early | **fixed** |
| Break phases | review for at most 2 min, rest, intention from the last minute | **fixed** |
| Warning | 5 min, stronger at 1 min, 10 s countdown | setting |
| Call delay cap | 30 min, then lock anyway | setting |
| Meeting hold | one per Toronto Day, 60 min cap, for a busy event whose title contains a Meeting pattern | **fixed** (patterns are a setting) |
| Idle that counts as a break | ≥ the break length with no input | **fixed** |
| Check-in prompt | at most once every 2 hours, skippable | setting |
| Storm or Rain cap | sections ≤ 25 min while the Day's newest Check-in is Rain or Storm | setting |
| Storm or Rain extra break | +5 min on every break that starts while the Day's newest Check-in is Rain or Storm | setting (1–45) |
| Calendar gap | breaks end ≥ 5 min before an event, so Work sessions end ≥ 10 min before it, or 15 on a Storm or Rain Day | setting |

## State model

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> Working: auto-start, pomo start, or plan
  Working --> Warning: 5 min left
  Warning --> CallHold: section ends during a call, or a Held meeting with today's Meeting hold unused
  CallHold --> Break: call and Held meeting end, or cap reached
  Warning --> Break: section ends (missed)
  Working --> Break: pomo done (finished early)
  Warning --> Break: pomo done (finished early)
  Working --> Idle: idle ≥ break length (counts as a break)
  Break --> Working: time up and intention set, next section in the plan
  Break --> Idle: time up and intention set, no sections left
```

- **Section**: one unit of work with a label, planned minutes and an outcome: `done` (finished early or on time) or `missed` (the lock came down first).
- **Plan**: an ordered list of sections for one task. A manual or auto-started session is a plan of one section. Every section has a label: an auto-start takes the waiting intention, and `pomo start` and the menu refuse a blank one.
- **Intention**: set on the break lock for the next section; the break holds past its time until one is set. It replaces the next planned label. After a plan's last section, or when set while idle, it waits and labels the next auto-started section; a manual start or an agent's plan drops it. In a section, the menu bar renames the running section.
- **Extension path**: only `pomo extend` adds time to a section or ends a break early, within the limits above. Otherwise re-planning creates a new plan after the break. A Meeting hold isn't an extension: like a call hold it delays the break, bounded by a fixed 60-minute cap and once a Toronto Day, and never shortens the break.
- **Meeting hold**: a section that runs out during a Held meeting (a busy Mac Calendar event whose title contains a Meeting pattern, ignoring case) waits in CallHold. The patterns are a password-protected setting; the cap and the once-a-day limit are fixed. A call and a Held meeting share one hold, and the earlier cap wins. A call alone never uses the day's Meeting hold.
- **Clock**: every duration is measured with `mach_continuous_time`, which keeps running in sleep. The wall clock only stamps events. A gap between the two is trigger 4.
- **Auto-start**: at any hour, day or night, when I'm in Idle, active (input in the last minute), and the calendar shows no event now, the daemon starts a 25-minute section (or the Storm/Rain cap if lower), clipped to the next event. It starts only once an intention waits; until then the lock asks for one. That lock is not a break, so escaping it is not trigger 6.
- **Offline default**: when the calendar can't be reached, auto-start assumes no event and runs 25-minute sections with 5-minute breaks.

## CLI (`pomo`)

The agent-facing contract. Every command prints JSON with `--json`.

| Command | Does |
|---|---|
| `pomo status` | Current state, section, time left, next break |
| `pomo context` | What an agent needs to plan: busy times for today, the Day's newest Check-in zone, the last 30 days of planned vs. actual per section |
| `pomo plan <file\|->` | Starts a plan from JSON: `{"task": "...", "sections": [{"label": "...", "minutes": 20}]}`. Rejects the whole plan if any section breaks a rule, and says which rule. |
| `pomo start [--minutes N] [--label "..."]` | One-section plan. Same checks. |
| `pomo done` | Ends the current section as `done` and starts its break now |
| `pomo extend` | Adds 30 min to the section or call or meeting hold, or ends the break with a 30-min run of the same section. Refused outside the work day and after 3 a day |
| `pomo settings` | Opens the settings UI; changes need the password |
| `pomo settings set-meeting-patterns ["..."]` | Replaces the Meeting patterns; none turns the Meeting hold off. Needs the password |

No `skip`, `stop` or `pause` command exists.

**Agent skill**: a Claude skill, `plan-pomodoro`, in this repo. It runs `pomo context`, splits the task into logical sections that fit the rules and the calendar, shows me the plan, then runs `pomo plan`. After a missed section, it asks how much is left and re-plans.

## Mac lock

Proven by the [lock prototype](../research/macos-break-blocker.md#prototype-result-2026-11-29-macos-2721-one-screen) (branch `prototype/lock-probe`).

- **Windows**: one borderless window per screen at `CGShieldingWindowLevel()`, `[.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]`, rebuilt on screen changes.
- **Kiosk options**: `hideDock`, `hideMenuBar`, `disableProcessSwitching`, `disableForceQuit`, `disableSessionTermination`, `disableAppleMenu`, `disableHideApplication`.
- **Event tap**: drops every key event except volume and brightness. While the lock is down, plain typing keys pass too, with Shift at most (arrows may carry fn). Escape, function keys and every Command, Control or Option shortcut stay dropped. Needs Accessibility for the lock app.
- **Intention field**: only on the menu-bar screen. Its field editor has no context menu or text services, since Look Up, Services and web search open other apps.
- **Front check**: re-activates on `didResignActive` or another app's activation, and logs each one as trigger 6.
- **Self-test**: on launch, after an OS update and after a screen change, the app shows a 1-second invisible lock and checks every screen is covered and the tap is on. Failure is trigger 7.
- **Lock screen content**: three phases, with the same windows, kiosk options and event tap in each.
  - **Review**, until "Rest" is pressed or 2 minutes pass: countdown, the section label, the Check-in picker when due, "Did you do it?", the stand-up note, the Day timeline, and today's calendar with a form that adds an event to the Mac's default calendar.
  - **Rest**: countdown, one suggestion, the body check "Water? Food? Toilet? Move?" as plain text, and a button that brings the stand-up note back.
  - **Intention**, from the last minute until the break ends: the intention field until set, both extend buttons, and a Check-in or review still unanswered.

## Call detection

1. **Device level**: `kAudioDevicePropertyDeviceIsRunningSomewhere` on input devices, and `kCMIODevicePropertyDeviceIsRunningSomewhere` on cameras.
2. **Process level**: CoreAudio process objects name the apps using the mic. An allow-list of dictation apps (Wispr Flow, macOS Dictation, Hex) doesn't count as a call.
3. **Hold**: a section that ends during a call waits in CallHold until the call ends or the cap is reached. The hold is logged, not alerted.

## Tamper handling

| # | Trigger | Detected by |
|---|---|---|
| 1 | App killed during a break | Daemon sees the app's XPC connection drop in Break |
| 2 | Helper unloaded or deleted | Missed healthchecks.io ping |
| 3 | App uninstalled | Missed ping |
| 4 | Clock or time zone changed | Wall-clock vs. monotonic gap > 2 min; `NSSystemClockDidChange` |
| 5 | Shutdown or restart during a break | Daemon finds an unfinished break at boot |
| 6 | Lock escaped | Front check in the app |
| 7 | Lock check failed | App reports to the daemon |
| 8 | Wrong password 3 times | Daemon counter |
| 9 | Network blocked | Missed ping while awake and online |
| 10 | Settings file deleted or corrupted after a password was set | At start: `config.json` unreadable, or missing while the `password-set` marker exists. Settings stay locked until that folder is removed by hand; a reinstall keeps it. |

- **Log**: append-only SQLite file in `/Library/Application Support/Pomodoro/`, root-owned, readable by me.
- **Push alerts**: the daemon posts to an ntfy topic the password holder subscribes to. The topic name is the secret, stored in the daemon's root-owned config.
- **Missed pings**: the daemon pings healthchecks.io every 5 minutes while awake and logged in. The check pauses through sleep using healthchecks' grace period plus a `/start` ping on wake.
- **Password**: set once by the holder. Stored as a salted PBKDF2 hash in the daemon's config, not the Keychain, so my login can't read or replace it.

## Install and signing

No paid Apple Developer account: the app is for one Mac only.

- **No `SMAppService`, no notarization**: `just install` copies the app to `/Applications`, the daemon plist to `/Library/LaunchDaemons` and the relauncher plist to `/Library/LaunchAgents`, then runs `launchctl bootstrap`. Both plists are root-owned, so changing them needs `sudo`, which is a logged tamper path.
- **Stable signing identity**: sign every binary with one local identity, either the free Apple ID "Personal Team" in Xcode or a self-signed code-signing certificate. Accessibility grants are tied to the signature, so ad-hoc signing would drop the grant on every rebuild.
- **Uninstall**: `just uninstall` asks the daemon first, which requires the settings password. Removing files by hand is triggers 2 and 3.

## Journal changes

Uploads use the Macs' existing Access service token. Access admits that token per path, so each new `/mac` path needs adding to the Access policy (`scripts/owner-gate.sh`).

| Change | Detail |
|---|---|
| **Migration `0013_pomodoro.sql`** | `pomodoro_sections` (id, client_id, device, plan_id, task, label, planned_minutes, started_at, ended_at, outcome) and `pomodoro_events` (id, client_id, device, at, type, detail). `client_id` makes uploads idempotent. |
| **`POST /api/pomodoro/mac`** | Batch upload of sections and events, `authorizeWriter`, like `/api/screen-time/mac` |
| **`GET /api/plan/busy/mac`** | Busy times for the daemon's auto-start and `pomo context`. Today `/api/plan/busy` is owner-only (`authorize`). |
| **`POST /api/check-ins/mac`** | Saves a Check-in from the lock screen: score, zone, `doing` = section label |
| **`GET` and `POST /api/pomodoro/now/mac`** | The shared timeline: the current section or break. The phone and the Macs read it, and claim it on start. |
| **Dashboard** | Breaks taken, focus minutes, on-time rate, planned vs. actual, tamper events |
| **Target measure** | `focus-time`, like `screen-time` (rebuilds `goal_targets` for the CHECK) |
| **Glossary** | Add **Section**, **Plan** (check for a clash with "Plan the day"), **Break** |

## Android companion

- **App**: "Orca blocker" (`dev.fullchee.orcablocker`), a small Kotlin app in the journal repo's `shell/android/blocker/`. I install each version by hand.
- **Sign-in**: its own Access service token, pasted into its setup screen. Access admits the token to `/api/pomodoro/mac` and `/api/pomodoro/now/mac` only.
- **Blocker**: an `AccessibilityService` watches the foreground app. When Orca (`dev.orca.app`) opens during a break, it shows a full-screen activity with the countdown, then sends me home.
- **Auto-start**: Orca opens with no section running → `POST /api/pomodoro/now/mac` claims a 25-minute section.
- **Sync**: polls `/api/pomodoro/now/mac` every 30 s while Orca is open, and receives an FCM push on change if polling proves too slow.
- **Turned off**: the app queues a tamper event at once, and a system job sends it when there is a network.
- **Force-stopped**: the app logs it the next time it opens or is turned on.
- **Alert**: the Worker sends the ntfy alert for tamper events from device `phone`. The Macs send their own.
- **Limit**: a blocker that is force-stopped or uninstalled, and never opened again, reports nothing.

## Build plan

Each milestone ends with something I can use daily.

| # | Milestone | Repo | Done when |
|---|---|---|---|
| **M1** | **Lock and timer, app only.** State model, rules, menu-bar timer, warning, lock, `done`, sleep as break, self-test. Manual start. | pomodoro | I use it for a day with manual starts, and every break locks |
| **M2** | **Daemon, relauncher and CLI.** XPC, timeline moves to the daemon, `pomo status/start/done/plan`, settings password. | pomodoro | Killing the app relaunches it into the lock; `pomo plan` runs a 3-section plan |
| **M3** | **Calls, idle and local auto-start.** Mic and camera detection with the dictation allow-list, CallHold, idle as break, auto-start without the calendar. | pomodoro | A Zoom call delays the lock; walking away counts as a break |
| **M4** | **Tampering.** Tamper log, all 9 triggers, penalty, ntfy, healthchecks. | pomodoro | Each trigger, fired by hand, reaches the holder's phone |
| **M5** | **Journal sync.** Migration, `/mac` routes, uploads with an offline queue, calendar-aware auto-start, Check-in picker. | both | A day's sections appear in D1; a lock-screen Check-in shows in the Journal |
| **M6** | **Agent planning.** `pomo context`, `plan-pomodoro` skill, Storm/Rain cap, re-plan after a miss. | pomodoro | An agent plans and starts a task around a meeting |
| **M7** | **Dashboard and Target.** | journal | The week's stats show on the phone |
| **M8** | **Android companion.** Shared timeline, Orca blocker, phone auto-start. | journal | Orca is blocked on the phone during a Mac break |

## Testing

- **Core logic**: the state model, rules and plan checks are a Swift package with no AppKit, tested with Swift Testing. A fake clock drives sleep, clock changes and call holds.
- **Daemon**: XPC contract tests against the core with a fake transport.
- **Lock**: the self-test is the automated check. Manual escape runs repeat the prototype's list on each macOS major version and with 2 screens.
- **Journal**: Worker route tests in `worker/test`, like `screen-time`.

## Open questions

- **Offline phone and Mac:** both could start a section while offline, giving two claims. Proposal: the earlier `started_at` wins, and the other device's section becomes a plain log entry.
- **"Plan" in the Journal:** the name may clash with "Plan the day". If so, pick another name in the Glossary.
