# Activity log and tamper alerts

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
