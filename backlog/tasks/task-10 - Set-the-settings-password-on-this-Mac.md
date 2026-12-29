---
id: TASK-10
title: Set the settings password on this Mac
status: To Do
assignee: []
created_date: '2026-11-30T14:30:18Z'
updated_date: '2026-12-29T17:21:38Z'
field_updated_at:
  content: '2026-12-29T17:21:38.777Z'
labels:
  - ready-for-human
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/10
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Pomodoro is installed on this Mac and its self-test passes, but no settings password exists yet. Until the holder sets one, anyone can change settings or uninstall.

## Steps

1. The password holder runs `pomo settings set-password` at this Mac's terminal.
2. Leave the current password blank the first time.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 `pomo settings` shows a password is set
- [ ] #2 `pomo settings set <name> <value>` asks for the password
<!-- AC:END -->
