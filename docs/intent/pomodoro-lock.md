# Pomodoro lock: confirmed intent

Confirmed 2026-11-29 in an interview. Research behind it: [macos-break-blocker.md](../research/macos-break-blocker.md).

## Core

- **Outcome**: a macOS Swift Pomodoro app. When a work session ends, a full-screen lock blocks the computer for the whole break. Only an extension ends a break early.
- **User**: me, on my Mac and Android phone, with admin and `sudo` kept.
- **Why**: I dismiss or ignore break reminders, forget to start a timer and work for hours.
- **Success**: breaks happen every cycle, on both devices. Every way around a break either fails or alerts the password holder.

## Sessions

- **Length**: 10–45 minutes. The 45-minute cap is a hard-coded constant; no setting or password raises it.
- **Auto-start**: at any hour, a session starts on its own when I use the Mac with no session running and no calendar event now. The Mac reads the calendar through the Journal Worker and from its own Calendar app. Offline, it assumes no event and runs 25-minute sessions with 5-minute breaks.
- **Install**: no paid Apple Developer account. `just install` places root-owned launchd plists; binaries use one stable local signing identity.
- **Agent plans**: an agent splits a task into logical sections, checks my calendar to plan around meetings, and starts the plan through a CLI. It can't change settings. It extends a section only when I ask.
- **Extensions**: +30 minutes to a section, or ending a break with 30 more minutes of its section, at most 3 times a day and only in the work day (Monday to Friday, work hours a setting). It may pass 45 minutes and works on Storm or Rain days, for impromptu meetings. Added 2026-11-30.
- **Otherwise no extensions**: when a section runs out, the lock comes down on time and the section counts as missed. After the break, the agent re-plans the rest.
- **Early finish**: finishing a section early starts its break early.
- **Intention**: every break asks for the next session's intention, prefilled with the plan's next label. The break can't end until I enter one; past its time, the lock holds until I do. The intention labels the next session. I can change it mid-session from the menu bar.
- **Review**: the break lock asks "Did you do it?" (Yes, Partly, No) about the section just ended. It's optional and goes to the Journal.
- **Breaks**: 5 minutes after sections up to 30 minutes, 10 minutes after longer ones. Sleep counts as break time (monotonic `mach_continuous_time`), and closing the lid sends no alert.
- **Storm or Rain**: when the Day's newest Check-in is Rain or Storm, the agent caps sections at 25 minutes.
- **Warning**: 5 minutes before each lock, getting stronger at 1 minute and ending in a 10-second countdown.
- **Calls**: the break waits while the mic or camera is in use, up to a cap. Dictation apps don't count.

## Lock and tampering

- **Mac lock**: borderless windows on every screen at shielding level, kiosk presentation options and a keyboard event tap. A self-test runs after OS updates and display changes.
- **Processes**:
  - **App**: draws the lock.
  - **Relauncher**: a user-level KeepAlive agent restarts the app if it's killed.
  - **Root helper**: a daemon owns the schedule, the tamper log and the uploads.
- **Settings password**: someone else holds it. It guards settings, disabling and uninstalling. It never ends a break.
- **Tamper penalty**: each tamper event makes the next break longer.
- **Tamper alerts**: go to the password holder by phone push (ntfy, Pushover or Telegram) and by missed check-ins (healthchecks.io). They fire on:
  1. **App killed** during a break
  2. **Helper unloaded** or deleted
  3. **App uninstalled**
  4. **Clock or time zone changed**
  5. **Shutdown or restart** during a break (reported at next boot)
  6. **Lock escaped** by a key, user switching or logout
  7. **Self-test failed**
  8. **Wrong settings password** 3 times in a row
  9. **Helper's network blocked** while the Mac is awake and online

## Journal integration (`~/personal-projects/journal`)

- **Data**: sessions, breaks, call delays, missed sections and tamper events go to a new table in the Journal's D1 database. They upload through `/api/pomodoro/mac` with the existing Access service token, and queue while offline.
- **Dashboard**: in the Journal. It shows breaks taken, focus time, sections finished on time, estimated vs. actual time, and tamper events. Focus time can become a Target measure.
- **Check-ins**: a Storm to Sun picker on the break lock screen, at most once every 2 hours. It can be skipped. It saves a real Check-in with `doing` set to the section label.
- **Android companion**: during a break, the Journal app blocks Orca. Opening Orca with no session running auto-starts one; the phone and Mac share one timeline. Disabling the blocker counts as tampering.

## Out of scope

- **Full tamper-proofing**: with admin, I can still remove the helpers by hand; the app detects it.
- **iOS**: not supported, matching the Journal.
- **App Store**: not distributed there.
- **Sharing stats**: the password holder sees alerts, not stats.
