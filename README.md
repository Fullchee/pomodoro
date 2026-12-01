# Pomodoro

A macOS menu-bar Pomodoro timer that locks every screen for the whole break. Only an extension, 3 a work day, ends a break early.

- **Why and what**: [intent](docs/intent/pomodoro-lock.md), [spec and build plan](docs/spec/pomodoro-lock.md), [research](docs/research/macos-break-blocker.md).
- **Status**: milestones M5 and M6. Sections, breaks and tamper events sync to the Journal, auto-start follows the calendar, the break lock asks for a Check-in, and an agent plans with `pomo context` and the [`plan-pomodoro`](.claude/skills/plan-pomodoro/SKILL.md) skill.

## Build and test

```sh
just test                                          # Swift Testing suites
just check                                         # shellcheck the install scripts, lint the plists
just sign_identity="Pomodoro Local Signing" all    # build/Pomodoro.app, build/pomodorod, build/pomo
```

`SIGN_IDENTITY` defaults to `-` (ad hoc), which is fine for a build check but not for daily use.

## Parts

| Part | Installed at | Runs as |
|---|---|---|
| **Daemon** `pomodorod` | `/Library/PrivilegedHelperTools`, plist in `/Library/LaunchDaemons` | root, KeepAlive. Owns the timeline, settings and password hash in `/Library/Application Support/Pomodoro` |
| **App** `Pomodoro.app` | `/Applications` | you. Polls the daemon over XPC and draws the warning and lock |
| **Relauncher** | plist in `/Library/LaunchAgents` | launchd KeepAlive: a killed app restarts within 2 s and re-locks |
| **CLI** `pomo` | `/usr/local/bin` | you or an agent |

The app and `pomo` reach the daemon through the Mach service `local.pomodoro.daemon`.

## Install

1. Build as yourself: `just sign_identity="Pomodoro Local Signing" all`.
2. Install: `just install`, in a terminal where you can type. A wizard runs the install script with `sudo`, which copies `build/`, writes root-owned plists and runs `launchctl bootstrap`. It refuses during a break. The wizard then checks that Pomodoro is on in System Settings → Privacy & Security → Device Control and Data Access (Accessibility before macOS 27), and opens that pane if not. Last, it asks you to pick **Run self-test** from Pomodoro's menu and allow Calendar access.
3. The password holder runs `pomo settings set-password` at your terminal. Leave the current password blank the first time.
4. The holder sets up alerts (see [Tamper alerts](#tamper-alerts)), then runs `pomo settings set-alerts`. A test push arrives right away.
5. Turn on Journal sync (see [Journal sync](#journal-sync)): the holder types the password into `pomo settings set-journal`.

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
| `pomo settings set-journal` | The Journal URL, device name and Access service token, typed without echo. Needs the password; a blank URL turns sync off |

Add `--json` to any command. Exit codes: 0 success, 1 refused, 2 bad usage. There is no `skip`, `stop` or `pause`.

## Signing identity

The lock's key event tap needs Device Control and Data Access (Accessibility before macOS 27). macOS ties that grant to the app's code signature. An ad-hoc signature changes on every build, so each rebuild silently drops the grant and the self-test fails with "tap is off".

Use one stable local identity for every build. No paid Apple Developer account is needed. Pick one:

1. **Self-signed certificate**: Keychain Access → Certificate Assistant → Create a Certificate. Name it `Pomodoro Local Signing`, type Self Signed Root, certificate type Code Signing. Then `security find-identity -v -p codesigning` lists it.
2. **Free Personal Team**: sign in with your Apple ID in Xcode → Settings → Accounts. Use the `Apple Development: …` identity it creates.

Then pass it on every build: `just sign_identity="Pomodoro Local Signing" app`.

## How it behaves

- **Start**: from the menu or `pomo`, 10–45 minutes, optionally with a label. The 45-minute cap is fixed in `Rules.swift`.
- **Warnings**: a banner at 5 minutes left, a red banner and beep at 1 minute, then a 10-second countdown.
- **Break**: borderless shield-level windows on every screen, kiosk options and a key tap that lets only volume and brightness through, plus plain typing while the lock asks for your next intention. The break ends only once its time is up and an intention is set, or early with **Add 30 min**. 5 minutes after sections up to 30 minutes, 10 after longer ones.
- **Done, start break now**: ends the section early and starts its break.
- **Add 30 min**: in the menu during a section, and on the break lock. A section, call hold or break gets 30 more minutes of the same section; past 45 minutes is fine, even on a Storm or Rain day. An extended section gets the long break; a break cut short carries its tamper penalty to the next break. Allowed 3 times a Journal Day, Monday to Friday, between the `workDayStartHour` and `workDayEndHour` settings (default 9-17, Toronto). The count survives restarts.
- **Sleep**: all timing uses `mach_continuous_time`, so sleep counts as break time. The daemon spots sleep as the gap between `mach_continuous_time` and `mach_absolute_time`. Sleeping at least a break's length mid-section ends the section as `rested`. A break that ends during sleep starts the next section on wake, not while the lid is shut, if its intention was set; otherwise the lock waits for one on wake.
- **Daemon restart**: the timeline is saved after every change and restored within the same boot. A reboot during a break is logged as trigger 5.
- **Quit**: the menu has no Quit; the relauncher restarts the app. During a break the app refuses to quit, and the daemon logs a dropped app as trigger 1. Only the installed `/Applications/Pomodoro.app` can attach as the lock, so a copy run from `build/` shows an error in its menu.
- **Settings**: changes need the password and apply from the next section. Every third wrong password in a row is trigger 8.
- **Auto-start**: at any hour, when nothing is running, you've used the Mac in the last minute and the calendar shows no event now, a 25-minute section starts. It ends at least 5 minutes before the next event; with under 10 minutes to spare, nothing starts. Offline, or with the calendar unreachable, it assumes no event. For the first 5 minutes, `pomo start` or `pomo plan` can replace it; the new plan counts from the auto-start.
- **Calendar**: busy times come from the Journal (Google Calendar) and the Mac's own Calendar app (every account in Internet Accounts) together. All-day, Free, declined and cancelled events don't count. Without Calendar access, `pomo context` shows `calendar not-allowed`.
- **Check-in**: the break lock shows a Storm to Sun picker (1-8) at most once every 2 hours. Skip also waits 2 hours. An answer saves a real Check-in in the Journal, with `doing` set to the section's label.
- **Storm or Rain**: when today's newest lock-screen Check-in is Storm or Rain, sections are capped at 25 minutes: `pomo plan` and `pomo start` refuse longer ones, and auto-start runs at most 25.
- **Calls**: when a section runs out while the mic or camera is in use, the break waits (menu bar shows `Call 2m`, in whole minutes). It starts when the call ends, or after 30 minutes. Dictation apps (Wispr Flow, macOS Dictation, Hex) don't count. Each hold logs the apps holding the mic.
- **Walking away**: idle at least as long as the break ends the section as `rested`. Idle during a call never counts.

## Tamper alerts

Every tamper event goes to the unified log (subsystem `local.pomodoro`) and to an append-only SQLite log you can read:

```sh
sqlite3 "/Library/Application Support/Pomodoro/tamper.sqlite" 'SELECT at, trigger, detail, counted, penalty_minutes FROM tamper_events'
```

Each event adds 5 minutes to the next break, up to 30. Repeats of one trigger within a minute are logged but count once.

| # | Trigger | Caught by |
|---|---|---|
| 1 | App killed during a break | Daemon: the app's connection drops, or a break starts with no app |
| 2 | Helper unloaded or deleted | Daemon: a helper file vanishes. Unloaded: missed healthchecks ping |
| 3 | App uninstalled | Daemon: the app binary vanishes. Also: no app, no pings |
| 4 | Clock or time zone changed | Daemon: wall clock vs. monotonic gap over 2 min, or `/etc/localtime` changes |
| 5 | Restart during a break | Daemon at boot |
| 6 | Lock escaped | App front check |
| 7 | Self-test failed | App |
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
| Finished sections and events (`break`, `call-hold`, `rested`, `tamper-<trigger>`, …) | `POST /api/pomodoro/mac` |
| The shared timeline: a claim at each section start, and again with the end | `POST /api/pomodoro/now/mac` |
| Lock-screen Check-ins | `POST /api/check-ins/mac` |
| Today's busy times, every 5 minutes | `GET /api/plan/busy/mac` |

- **Offline**: everything queues in `/Library/Application Support/Pomodoro/journal.json` and retries every minute. Each item has a client id, so a retry never stores it twice.
- **Shared timeline**: when the phone holds it (409), the Mac keeps its section as a plain log entry. An auto-started section claims only after its 5-minute takeover window.
- **Logs**: failed and refused calls go to the unified log (subsystem `local.pomodoro`).

Setup:

1. In Cloudflare Access, admit the Macs' service token to `api/pomodoro/mac`, `api/pomodoro/now/mac`, `api/plan/busy/mac` and `api/check-ins/mac` (the Journal's `scripts/owner-gate.sh` walks through it).
2. Read the token from this Mac's Keychain: `security find-generic-password -s journal-screen-time -a client-id -w`, then `-a client-secret`.
3. Run `pomo settings set-journal`. The holder types the password; you type the Journal URL, a device name (blank for `mac`) and the token.
