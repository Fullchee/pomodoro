# Pomodoro

A macOS menu-bar Pomodoro timer that locks every screen for the whole break. Only an extension, 3 a work day, ends a break early.

- **Why and what**: [intent](docs/intent/pomodoro-lock.md), [spec and build plan](docs/spec/pomodoro-lock.md), [research](docs/research/macos-break-blocker.md).
- **Status**: milestones M5 and M6. Sections, breaks and tamper events sync to the Journal, auto-start follows the calendar, the break lock asks for a Check-in, and an agent plans with `pomo context` and the [`plan-pomodoro`](.claude/skills/plan-pomodoro/SKILL.md) skill.

## Build and test

```sh
just test    # Swift Testing suites
just check   # shellcheck the install scripts, lint the plists
just build   # build/Pomodoro.app, build/pomodorod, build/pomo
```

`just build` and `just install` need a signing identity; see [Signing identity](#signing-identity).

The pre-commit hook lints staged Swift and shell files and scans staged changes for secrets with betterleaks. If betterleaks flags a made-up value, add it to `.betterleaks.toml`.

## Parts

| Part | Installed at | Runs as |
|---|---|---|
| **Daemon** `pomodorod` | `/Library/PrivilegedHelperTools`, plist in `/Library/LaunchDaemons` | root, KeepAlive. Owns the timeline, settings and password hash in `/Library/Application Support/Pomodoro` |
| **App** `Pomodoro.app` | `/Applications` | you. Polls the daemon over XPC and draws the warning and lock |
| **Relauncher** | plist in `/Library/LaunchAgents` | launchd KeepAlive: a killed app restarts within 2 s and re-locks |
| **CLI** `pomo` | `/usr/local/bin` | you or an agent |

The app and `pomo` reach the daemon through the Mach service `local.pomodoro.daemon`.

## Install

1. Set up, build and install: `just install`, as yourself, in a terminal where you can type. On a new clone, run `./setup.sh` instead, because it installs `just`. The script is safe to run again. It installs the tools with Homebrew and mise and the lefthook git hooks, then runs `just build`. Next it runs the install script with `sudo`, which copies `build/`, writes root-owned plists and runs `launchctl bootstrap`. It refuses during a break. The script then checks that Pomodoro is on in System Settings → Privacy & Security → Device Control and Data Access (Accessibility before macOS 27), and the same for Calendars. It opens a pane only when Pomodoro is off there. It then runs the menu's **Check lock** itself and shows any failure. Last, it opens the Jira and Todoist token pages and asks you to paste each token. Press Enter at a token prompt to skip that service.
2. The password holder runs `pomo settings set-password` at your terminal. Leave the current password blank the first time.
3. The holder sets up alerts (see [Tamper alerts](#tamper-alerts)), then runs `pomo settings set-alerts`. A test push arrives right away.
4. Turn on Journal sync (see [Journal sync](#journal-sync)): run `pomo settings set-journal`. Once a password is set, the holder types it first.

### From a GitHub release

Each release has `Pomodoro-vX.Y.Z-macos-arm64.zip` and `SHA256SUMS`. CI builds them from the tag and signs them with the "Pomodoro Release Signing" certificate. The Device Control grant then carries over between releases.

```sh
gh release download vX.Y.Z -R Fullchee/pomodoro
shasum -a 256 -c SHA256SUMS
gh attestation verify Pomodoro-vX.Y.Z-macos-arm64.zip --repo Fullchee/pomodoro
ditto -x -k Pomodoro-vX.Y.Z-macos-arm64.zip .
cd Pomodoro-vX.Y.Z-macos-arm64 && ./setup.sh
```

The app is not notarized. If you download the zip in a browser instead, macOS blocks the first launch. Open System Settings → Privacy & Security and click Open Anyway.

To cut a release, merge the open "bump version" PR, then push a tag that matches `App/Info.plist`: `git tag v0.2.0 && git push origin v0.2.0`. `just package v0.2.0` builds the same zip locally.

`just uninstall` asks the daemon first. It needs the settings password and refuses during a break. It keeps `/Library/Application Support/Pomodoro`, so a reinstall can't reset the password. If `config.json` is deleted or corrupted after a password was set, the daemon locks every settings change and logs tamper trigger 10. Only removing that whole folder by hand clears it, and the stopped health pings tell the holder.

## `pomo`

| Command | Does |
|---|---|
| `pomo status` | State, section, time left, next break |
| `pomo context` | What an agent plans with: today's busy times, the newest Check-in zone, the section range and 30 days of planned vs. actual |
| `pomo start [--minutes N] [--label "..."]` | One-section plan, 10-45 min |
| `pomo plan <file\|->` | Starts `{"task": "...", "sections": [{"label": "...", "minutes": 20}]}`; rejects the whole plan and names the broken rule |
| `pomo done` | Ends the section and starts its break now |
| `pomo extend` | Adds 30 min to the section, or ends the break with 30 more min of the same section. 3 a day, Monday to Friday in work hours |
| `pomo settings` | Lists settings; `pomo settings set <name> <value>` changes one with the password |
| `pomo settings set-alerts` | Holder only: the ntfy topic URL and healthchecks.io ping URL, typed without echo |
| `pomo settings set-meeting-patterns ["..."]` | Replaces the Meeting patterns: events whose title contains one hold one break a day. Needs the password; no patterns turns it off |
| `pomo settings set-journal` | The Journal URL, device name and Access service token, typed without echo. Needs the password once one is set; a blank URL turns sync off |

Add `--json` to any command. Exit codes: 0 success, 1 refused, 2 bad usage. There is no `skip`, `stop` or `pause`.

## Signing identity

The lock's key event tap needs Device Control and Data Access (Accessibility before macOS 27). macOS ties that grant to the app's code signature. An ad-hoc signature changes on every build, so each rebuild silently drops the grant and the lock check fails with "tap is off".

Use one stable local identity for every build. No paid Apple Developer account is needed. Pick one:

1. **Self-signed certificate**: `setup.sh` creates `Pomodoro Local Signing` in your login keychain. Then `security find-identity -p codesigning` lists it. macOS marks it not trusted, but `codesign` uses it, and the signature names its hash.
2. **Free Personal Team**: sign in with your Apple ID in Xcode → Settings → Accounts. Use the `Apple Development: …` identity it creates.

`just build` signs with `Pomodoro Local Signing`. For the Personal Team identity, run `just signing=apple setup` (or `build`).

## How it behaves

- **Start**: the menu's **Start…** asks what you are working on and runs 25 minutes. A blank answer starts nothing. `pomo start --label "..."` takes 10–45 minutes; it refuses a missing label. The 45-minute cap is fixed in `Rules.swift`.
- **Warnings**: a banner at 5 minutes left, a red banner and beep at 1 minute, then a 10-second countdown.
- **Break**: borderless shield-level windows on every screen, kiosk options and a key tap that lets only volume and brightness through, plus plain typing while the lock asks for your next intention. The break ends only once its time is up and an intention is set. Every break is 5 minutes, fixed in `Rules.swift`. The lock's "+5 min break" button extends it. Only **Add 30 min** ends it early.
- **Stand-up note**: the break lock has a box for what you did today. Type "- " to start a bullet; Tab and Shift-Tab nest it. The B and I buttons bold and italicize, because the lock blocks Command. **Copy for Slack**, on the lock or in the menu bar, copies it with its formatting for the stand-up channel. The note stays until you click **Clear** twice. Mid-session, press Hyper-K (Control-Option-Shift-Command-K) in any app, or click **Edit stand-up note…** in the menu, to open the whole note in a floating window. Escape or Hyper-K closes it. When a lock lifts or the window closes, a changed note goes to the Journal as plain text.
- **Day timeline**: under the agenda, the break lock draws today's sessions from every device as a calendar day, from midnight, scrolled to the last few hours. Done sessions are solid red, missed ones are dashed outlines, and the plan's next session is striped. A red line marks now. It shows this Mac's sessions even offline.
- **Editing the Day timeline**: you drag over empty time to add a session, or click it for a 25-minute one. Then you type a label and press Save. You click a session to change its label or task, or to delete it. You drag a session to move it, or drag its top or bottom edge to change its times. Times snap to 5 minutes and stay between midnight and now. Every change goes to the Journal, so other devices see it.
- **Jira tickets and Todoist tasks**: while the break lock asks for an intention, it lists your Jira tickets and Todoist tasks at the right edge. A click types one into the intention field. Press Return to set it. Each list shows at most 15 items. The token for each service stays in your login Keychain.
  - **Jira**: shows your open assigned issues. In Progress comes first, then Selected for Development, then To Do, then any other open status. Inside each status, higher priority comes first. To connect, run `just install`, or click **Connect Jira…** in the menu. Both open the [API token page](https://id.atlassian.com/manage-profile/security/api-tokens) and fill in the site and account email. A blank site disconnects.
  - **Todoist**: shows tasks due today or overdue. Higher priority comes first (p1 before p4), then the earliest due date. To connect, run `just install`, or click **Connect Todoist…** in the menu. Both open Todoist Settings > Integrations > Developer, where you copy the token. A blank token in the menu dialog disconnects.
- **Done, start break now**: ends the section early and starts its break.
- **Sleep**: all timing uses `mach_continuous_time`, so sleep counts as break time. The daemon spots sleep as the gap between `mach_continuous_time` and `mach_absolute_time`. Sleeping at least a break's length mid-section ends the section as `rested`. A break that ends during sleep starts the next section on wake, not while the lid is shut, if its intention was set; otherwise the lock waits for one on wake.
- **Daemon restart**: the timeline is saved after every change and restored within the same boot. A reboot during a break is logged as trigger 5.
- **Quit**: the menu has no Quit; the relauncher restarts the app. During a break the app refuses to quit, and the daemon logs a dropped app as trigger 1. Only the installed `/Applications/Pomodoro.app` can attach as the lock, so a copy run from `build/` shows an error in its menu.
- **Settings**: changes need the password and apply from the next section. Every third wrong password in a row is trigger 8.
- **Auto-start**: at any hour, when nothing is running, you've used the Mac in the last minute and the calendar shows no event now, the lock asks what you are working on. Setting that intention starts a 25-minute section named after it. Nothing ends that lock, but escaping it is not a tamper. The section ends at least 10 minutes before the next event, so its break ends 5 minutes before it; with under 10 minutes of work to spare, nothing starts. Without Calendar access, it assumes no event. For the first 5 minutes, `pomo start` or `pomo plan` can replace it; the new plan counts from the auto-start.
- **Calendar**: busy times come from the Mac's own Calendar app, and only from accounts whose name ends in `@citylitics.com` (`Rules.busyAccountDomain`). Add the work Google account in Internet Accounts. Personal events, and all-day, Free, declined and cancelled events, don't count. When the calendar can't be read, the menu and `pomo status` show a `Calendar:` line with the reason. `pomo context` gives the same reason as `calendar`, for example `not-allowed` without Calendar access. Every section, from `pomo start`, `pomo plan` or auto-start, ends at least `calendarGapMinutes` plus the 5-minute break before the next event, so the break ends before the event. A section still runs at least 10 minutes, and an event added mid-section never ends it in the past.
- **Check-in**: the break lock shows a Storm to Sun picker (1-8) at most once every 2 hours. Skip also waits 2 hours. An answer saves a real Check-in in the Journal, with `doing` set to the section's label.
- **Storm or Rain**: when today's newest lock-screen Check-in is Storm or Rain, sections are capped at 25 minutes: `pomo plan` and `pomo start` refuse longer ones, and auto-start runs at most 25.
- **Calls**: when a section runs out while the mic or camera is in use, the break waits (menu bar shows `Call 2m`, in whole minutes). It starts when the call ends, or after 30 minutes. Dictation apps (Wispr Flow, macOS Dictation, Hex) don't count. Each hold logs the apps holding the mic.
- **Held meetings**: `pomo settings set-meeting-patterns "Sprint planning" "1:1"` (with the password) names the meetings that matter. When a section runs out during a busy Mac Calendar event whose title contains one, ignoring case, the break waits (menu bar shows `Meeting 2m`). It starts when the meeting ends, or after 30 minutes, fixed. Only one Meeting hold per Toronto Day; later Held meetings get a normal break, and so does every event with no matching title. A call during a Held meeting shares the same hold. `pomo status` says whether today's Meeting hold is unused; `pomo settings set-meeting-patterns` with no patterns turns it off.
- **Walking away**: idle at least as long as the break ends the section as `rested`. Idle during a call never counts.
- **Add 30 min**: in the menu during a section, and on the break lock. A section, call or meeting hold, or break gets 30 more minutes of the same section; past 45 minutes is fine, even on a Storm or Rain day. Allowed 3 times a Journal Day, Monday to Friday, between the `workDayStartHour` and `workDayEndHour` settings (default 9-17, Toronto). The count survives restarts.

## Activity log

The daemon writes one line per event to a plain-text log you can read without `sudo`: sections, breaks, intentions, call holds, setting changes and tamper events.

```sh
tail -f "/Library/Application Support/Pomodoro/activity.log"
```

## Tamper alerts

Every tamper event goes to the unified log (subsystem `local.pomodoro`) and to an append-only SQLite log you can read:

```sh
sqlite3 "/Library/Application Support/Pomodoro/tamper.sqlite" 'SELECT at, trigger, detail, counted FROM tamper_events'
```

Tamper events never make a break longer. Repeats of one trigger within a minute are logged but push once.

| # | Trigger | Caught by |
|---|---|---|
| 1 | App killed during a break | Daemon: the app's connection drops, or a break starts with no app |
| 2 | Helper unloaded or deleted | Daemon: a helper file vanishes. Unloaded: missed healthchecks ping |
| 3 | App uninstalled | Daemon: the app binary vanishes. Also: no app, no pings |
| 4 | Clock or time zone changed | Daemon: wall clock vs. monotonic gap over 2 min, or `/etc/localtime` changes |
| 5 | Restart during a break | Daemon at boot |
| 6 | Lock escaped | App front check |
| 7 | Lock check failed | App |
| 8 | Wrong password 3 times | Daemon |
| 9 | Network blocked | Daemon: 2 pings in a row fail while a network path exists. Also: missed pings |

Holder setup:

1. **ntfy**: pick a long random topic, such as `pomodoro-<random>`, and subscribe to it in the ntfy phone app. The topic URL is `https://ntfy.sh/<topic>`.
2. **healthchecks.io**: create a check with a 5-minute period. Its grace time is the alert delay; a sleep or logout longer than it also alerts, then recovers on wake. Add the holder's phone (ntfy, email or the app) as its integration. Copy its ping URL.
3. Run `pomo settings set-alerts` at the Mac and type both. Blank clears one.

The daemon pings every 5 minutes while the app is attached, and sends `/start` after a sleep.

## Journal sync

The daemon syncs with the Journal Worker using the Macs' Access service token, from its root-owned config.

| Data | Route |
|---|---|
| Finished sections and events (`break`, `call-hold`, `meeting-hold`, `rested`, `standup-note`, `tamper-<trigger>`, …) | `POST /api/pomodoro/mac` |
| The shared timeline: a claim at each section start, and again with the end | `POST /api/pomodoro/now/mac` |
| Lock-screen Check-ins | `POST /api/check-ins/mac` |
| Today's sections from every device, every 5 minutes during a break | `GET /api/pomodoro/day/mac` |
| Sessions added, changed or deleted on the Day timeline | `POST /api/pomodoro/sections/mac` |

- **Offline**: everything queues in `/Library/Application Support/Pomodoro/journal.json` and retries every minute. Each item has a client id, so a retry never stores it twice.
- **Shared timeline**: every claim gets 200 with the timeline. When the phone holds it, the Mac keeps its section as a plain log entry. An auto-started section claims only after its 5-minute takeover window.
- **Logs**: failed and refused calls go to the unified log (subsystem `local.pomodoro`).

Setup:

1. In Cloudflare Access, admit the Macs' service token to `api/pomodoro/mac`, `api/pomodoro/now/mac`, `api/pomodoro/day/mac` and `api/check-ins/mac` (the Journal's `scripts/owner-gate.sh` walks through it).
2. Read the token from this Mac's Keychain: `security find-generic-password -s journal-screen-time -a client-id -w`, then `-a client-secret`.
3. Run `pomo settings set-journal`. If a password is set, the holder types it; otherwise press Enter. You type the Journal URL, a device name (blank for `mac`) and the token.
