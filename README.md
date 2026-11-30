# Pomodoro

A macOS menu-bar Pomodoro timer that locks every screen for the whole break. Nothing ends a break early.

- **Why and what**: [intent](docs/intent/pomodoro-lock.md), [spec and build plan](docs/spec/pomodoro-lock.md), [research](docs/research/macos-break-blocker.md).
- **Status**: milestone M1, the app alone with manual starts. The daemon, relauncher and `pomo` CLI arrive in M2.

## Build and test

```sh
make test                                     # Swift Testing suite for PomodoroCore
make app SIGN_IDENTITY="Pomodoro Local Signing"   # builds and signs build/Pomodoro.app
```

`SIGN_IDENTITY` defaults to `-` (ad hoc), which is fine for a build check but not for daily use.

## Signing identity

The lock's key event tap needs Accessibility. macOS ties that grant to the app's code signature. An ad-hoc signature changes on every build, so each rebuild silently drops the grant and the self-test fails with "tap is off".

Use one stable local identity for every build. No paid Apple Developer account is needed. Pick one:

1. **Self-signed certificate**: Keychain Access → Certificate Assistant → Create a Certificate. Name it `Pomodoro Local Signing`, type Self Signed Root, certificate type Code Signing. Then `security find-identity -v -p codesigning` lists it.
2. **Free Personal Team**: sign in with your Apple ID in Xcode → Settings → Accounts. Use the `Apple Development: …` identity it creates.

Then pass it on every build: `make app SIGN_IDENTITY="Pomodoro Local Signing"`.

## First run

1. Copy `build/Pomodoro.app` to `/Applications` and open it. A timer appears in the menu bar.
2. Grant Accessibility: System Settings → Privacy & Security → Accessibility → Pomodoro. Without it the lock has no key tap and the self-test fails.
3. Run **Run self-test** from the menu. It shows a 1-second invisible lock and reports any uncovered screen or missing tap.

## How M1 behaves

- **Start**: from the menu, 10–45 minutes, optionally with a label. The 45-minute cap is fixed in `Rules.swift`.
- **Warnings**: a banner at 5 minutes left, a red banner and beep at 1 minute, then a 10-second countdown.
- **Break**: borderless shield-level windows on every screen, kiosk options and a key tap that lets only volume and brightness through. 5 minutes after sections up to 30 minutes, 10 after longer ones.
- **Done, start break now**: ends the section early and starts its break.
- **Sleep**: all timing uses `mach_continuous_time`, so sleep counts as break time. Sleeping at least a break's length mid-section ends the section as `rested`.
- **Quit**: the menu offers it only while idle, and the app refuses to quit during a break. M2 adds the relauncher, so killing the app relaunches it.
