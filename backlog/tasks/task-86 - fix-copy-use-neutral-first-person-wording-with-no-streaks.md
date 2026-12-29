---
id: TASK-86
title: 'fix(copy): use neutral, first-person wording with no streaks'
status: To Do
assignee: []
created_date: '2026-12-20T21:23:33Z'
updated_date: '2026-12-29T17:21:34Z'
field_updated_at:
  content: '2026-12-29T17:21:34.100Z'
labels:
  - ready-for-agent
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/86
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** commands and failure words ("missed", "failed") add pressure and can set off demand avoidance (pushing back against imposed demands).

**Outcome:** UI copy is neutral and first-person.

**Why:** follows from the autonomy and anxiety findings; no study tested streaks in neurodivergent adults. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 7.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Grep the UI strings; replace commands with first-person wording ("Your planned break").
- [ ] #2 No UI string says "missed" or "failed"; "Ran out of time" stays.
- [ ] #3 No streak or score is added.
<!-- AC:END -->
