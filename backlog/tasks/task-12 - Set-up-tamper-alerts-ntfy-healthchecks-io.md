---
id: TASK-12
title: Set up tamper alerts (ntfy + healthchecks.io)
status: To Do
assignee: []
created_date: '2026-11-30T14:30:20Z'
updated_date: '2026-12-29T17:21:38Z'
field_updated_at:
  content: '2026-12-29T17:21:38.021Z'
labels:
  - ready-for-human
dependencies:
  - TASK-10
references:
  - https://github.com/Fullchee/pomodoro/issues/12
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Tamper events only reach the local log until alerts are configured. See README → Tamper alerts.

## Steps

1. **ntfy**: pick a long random topic (`pomodoro-<random>`), subscribe to it in the ntfy phone app. URL: `https://ntfy.sh/<topic>`.
2. **healthchecks.io**: create a check with a 5-minute period, add the holder's phone as its integration, copy the ping URL.
3. The holder runs `pomo settings set-alerts` at the Mac and types both URLs.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A test push arrives on the holder's phone right after `set-alerts`
- [ ] #2 The healthchecks.io check shows pings every 5 minutes
<!-- AC:END -->
