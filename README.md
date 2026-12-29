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

`just build` and `just install` need a signing identity; see [Signing identity](docs/install.md#signing-identity).

The pre-commit hook lints staged Swift and shell files and scans staged changes for secrets with betterleaks. If betterleaks flags a made-up value, add it to `.betterleaks.toml`.

## Tasks

Open work lives in `backlog/tasks/`. Run `mise exec -- backlog browser` to see the board. Commands: [docs/agents/issue-tracker.md](docs/agents/issue-tracker.md).

## Parts

| Part | Installed at | Runs as |
|---|---|---|
| **Daemon** `pomodorod` | `/Library/PrivilegedHelperTools`, plist in `/Library/LaunchDaemons` | root, KeepAlive. Owns the timeline, settings and password hash in `/Library/Application Support/Pomodoro` |
| **App** `Pomodoro.app` | `/Applications` | you. Polls the daemon over XPC and draws the warning and lock |
| **Relauncher** | plist in `/Library/LaunchAgents` | launchd KeepAlive: a killed app restarts within 2 s and re-locks |
| **CLI** `pomo` | `/usr/local/bin` | you or an agent |

The app and `pomo` reach the daemon through the Mach service `local.pomodoro.daemon`.

## Install

1. Run `just install` as yourself, in a terminal where you can type. On a new clone, run `./setup.sh` instead, because it installs `just`. Both are safe to run again.
2. The password holder runs `pomo settings set-password` at your terminal. Leave the current password blank the first time.
3. The holder sets up alerts (see [Tamper alerts](docs/tamper-alerts.md#tamper-alerts)), then runs `pomo settings set-alerts`. A test push arrives right away.
4. Turn on Journal sync (see [Journal sync](docs/journal-sync.md)): run `pomo settings set-journal`. Once a password is set, the holder types it first.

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

## More docs

- [Behavior](docs/behavior.md): what happens at each start, warning, break, call, meeting and sleep.
- [Install, release and uninstall](docs/install.md): what the install script does, signing, GitHub releases and removal.
- [Activity log and tamper alerts](docs/tamper-alerts.md): where events are logged, and how the holder sets up alerts.
- [Journal sync](docs/journal-sync.md): what syncs to the Journal, and how to turn it on.
