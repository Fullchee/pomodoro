# Journal sync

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
- **Logs**: each failed or refused call is one line in the activity log.

Setup:

1. In Cloudflare Access, admit the Macs' service token to `api/pomodoro/mac`, `api/pomodoro/now/mac`, `api/pomodoro/day/mac` and `api/check-ins/mac` (the Journal's `scripts/owner-gate.sh` walks through it).
2. Read the token from this Mac's Keychain: `security find-generic-password -s journal-screen-time -a client-id -w`, then `-a client-secret`.
3. Run `pomo settings set-journal`. If a password is set, the holder types it; otherwise press Enter. You type the Journal URL, a device name (blank for `mac`) and the token.
