---
id: TASK-13
title: Turn on Journal sync
status: To Do
assignee: []
created_date: '2026-11-30T14:30:21Z'
updated_date: '2026-12-29T17:21:37Z'
field_updated_at:
  content: '2026-12-29T17:21:37.033Z'
labels:
  - ready-for-human
dependencies:
  - TASK-10
references:
  - https://github.com/Fullchee/pomodoro/issues/13
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Sections, breaks, Check-ins and busy times stay local until Journal sync is on. See README → Journal sync.

## Steps

1. The holder runs `pomo settings set-journal` and types the settings password and the Journal Worker's Access service token.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A finished section shows up in the Journal
- [ ] #2 `pomo context` lists today's busy times from the calendar
<!-- AC:END -->
