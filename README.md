# Pomodoro

A macOS menu-bar Pomodoro timer that locks every screen for the whole break. Nothing ends a break early.

- **Why and what**: [intent](docs/intent/pomodoro-lock.md), [spec and build plan](docs/spec/pomodoro-lock.md), [research](docs/research/macos-break-blocker.md).
- **Status**: milestone M2. A root daemon owns the timeline, a launchd relauncher keeps the app alive, and `pomo` is the CLI.

## Build and test

```sh
make test                                          # Swift Testing suites
make check                                         # shellcheck the install scripts, lint the plists
make all SIGN_IDENTITY="Pomodoro Local Signing"    # build/Pomodoro.app, build/pomodorod, build/pomo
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

1. Build as yourself: `make all SIGN_IDENTITY="Pomodoro Local Signing"`.
2. Install as root: `sudo make install`. It copies `build/`, writes root-owned plists and runs `launchctl bootstrap`. It refuses during a break.
3. Grant Accessibility to Pomodoro (System Settings → Privacy & Security → Accessibility), then pick **Run self-test** from its menu.
4. The password holder runs `pomo settings set-password` at your terminal. Leave the current password blank the first time.

`sudo make uninstall` asks the daemon first. It needs the settings password and refuses during a break. It keeps `/Library/Application Support/Pomodoro`, so a reinstall can't reset the password.

## `pomo`

| Command | Does |
|---|---|
| `pomo status` | State, section, time left, next break |
| `pomo start [--minutes N] [--label "..."]` | One-section plan, 10-45 min |
| `pomo plan <file\|->` | Starts `{"task": "...", "sections": [{"label": "...", "minutes": 20}]}`; rejects the whole plan and names the broken rule |
| `pomo done` | Ends the section and starts its break now |
| `pomo settings` | Lists settings; `pomo settings set <name> <value>` changes one with the password |

Add `--json` to any command. Exit codes: 0 success, 1 refused, 2 bad usage. There is no `extend`, `skip`, `stop` or `pause`.

## Signing identity

The lock's key event tap needs Accessibility. macOS ties that grant to the app's code signature. An ad-hoc signature changes on every build, so each rebuild silently drops the grant and the self-test fails with "tap is off".

Use one stable local identity for every build. No paid Apple Developer account is needed. Pick one:

1. **Self-signed certificate**: Keychain Access → Certificate Assistant → Create a Certificate. Name it `Pomodoro Local Signing`, type Self Signed Root, certificate type Code Signing. Then `security find-identity -v -p codesigning` lists it.
2. **Free Personal Team**: sign in with your Apple ID in Xcode → Settings → Accounts. Use the `Apple Development: …` identity it creates.

Then pass it on every build: `make app SIGN_IDENTITY="Pomodoro Local Signing"`.

## How it behaves

- **Start**: from the menu or `pomo`, 10–45 minutes, optionally with a label. The 45-minute cap is fixed in `Rules.swift`.
- **Warnings**: a banner at 5 minutes left, a red banner and beep at 1 minute, then a 10-second countdown.
- **Break**: borderless shield-level windows on every screen, kiosk options and a key tap that lets only volume and brightness through. 5 minutes after sections up to 30 minutes, 10 after longer ones.
- **Done, start break now**: ends the section early and starts its break.
- **Sleep**: all timing uses `mach_continuous_time`, so sleep counts as break time. The daemon spots sleep as the gap between `mach_continuous_time` and `mach_absolute_time`. Sleeping at least a break's length mid-section ends the section as `rested`.
- **Daemon restart**: the timeline is saved after every change and restored within the same boot. A reboot during a break is logged as trigger 5.
- **Quit**: the menu has no Quit; the relauncher restarts the app. During a break the app refuses to quit, and the daemon logs a dropped app as trigger 1. Only the installed `/Applications/Pomodoro.app` can attach as the lock, so a copy run from `build/` shows an error in its menu.
- **Settings**: changes need the password and apply from the next section. Every third wrong password in a row is trigger 8. Until M4, tamper triggers go to the unified log (subsystem `local.pomodoro`).
