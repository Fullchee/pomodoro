---
name: plan-pomodoro
description: Split a task into 10-45 minute Pomodoro sections around today's calendar, show the plan, then start it with `pomo plan`. Use when the user asks to plan, schedule or start focused work on a task, says "pomodoro" or "plan this", or after a section ran out of time and the rest needs re-planning.
---

# Plan a Pomodoro

`pomo` talks to the root daemon that owns the timer and the break lock. You can start a plan. You can't skip or shorten a break, or change settings: `pomo` has no command for those, so never look for one. Run `pomo extend` only when the user asks for more time; see step 5.

## 1. Read the context

```sh
pomo context --json
```

Use these fields:

| Field | Meaning |
|---|---|
| `status.phase` | `idle`, `working`, `warning`, `callHold` or `break` |
| `status.canStartPlan` | `true` when `pomo plan` is accepted now. An auto-started section can be replaced only in its first 5 minutes. |
| `busy` | Today's calendar events, ISO 8601 UTC. Empty when `calendar` isn't `ok`: then plan as if there are no events. |
| `minSectionMinutes`, `maxSectionMinutes` | The section range. `maxSectionMinutes` is 25 on a Storm or Rain day. |
| `checkInZone`, `rules.stormOrRainExtraBreakMinutes` | On a `storm` or `rain` day, every break is this many minutes longer. |
| `calendarGapMinutes` | Each section's break must end at least this long before an event. |
| `history` | The last 30 days of sections, `plannedMinutes` against `actualMinutes`. |

If `status.canStartPlan` is `false`, say when the current section or break ends (`status.remainingSeconds`) and stop. Offer to plan then.

## 2. Split the task

1. Ask what "done" looks like if the task is vague. One question, then plan.
2. Cut the task into logical sections: each ends at a natural stopping point and has a short label (under 60 characters), such as "Write the migration".
3. Size each section from `history`. When similar sections ran over, plan more time or more sections.
4. Keep each section between `minSectionMinutes` and `maxSectionMinutes`.
5. Lay the sections out from now: each section, then its break, then the next. A break is 5 minutes after a section of up to 25, and 10 after a longer one, plus `rules.stormOrRainExtraBreakMinutes` when `checkInZone` is `storm` or `rain`. When a section's break would end within `calendarGapMinutes` of an event, or overlap one, stop the plan before that section. The daemon ends any section that runs later than this early, so the plan would not match. The rest becomes a second plan after the event.

A plan runs back to back with no pauses, so never span a meeting with one plan.

## 3. Show the plan

Show a table with each section's label, minutes, start and end in the user's local time, and the break after it. Name the next event if the plan stops for one. Wait for a yes, or adjust.

## 4. Start it

Write the plan as JSON and pipe it in:

```sh
pomo plan - --json <<'EOF'
{"task": "Ship the upload queue", "sections": [{"label": "Write the queue", "minutes": 25}, {"label": "Tests", "minutes": 20}]}
EOF
```

- **Exit 0**: the plan started. Report the first section and when its break locks the screen.
- **Exit 1**: read `error`. It names the broken rule, such as a section over the Storm or Rain cap. Fix the plan and show it again.

## 5. Re-plan after a missed section

When `pomo status --json` shows `"outcome": "missed"` (the section ran out of time), wait for the break to end. The break ends only after the user types an intention on the lock; `"intentionDue": true` means it's still waiting. Then:

1. Ask how much of that section is left.
2. Run `pomo context --json` again.
3. Plan the remaining work from step 2, starting with what was left.

Never offer `pomo extend`: it adds 30 min, or ends a break with 30 more min, only 3 times a work day, so it's the user's call. When they ask, run it; exit 1 names why it was refused (outside work hours, none left). `status.canExtend` and `status.extensionsLeft` show whether it would work.
