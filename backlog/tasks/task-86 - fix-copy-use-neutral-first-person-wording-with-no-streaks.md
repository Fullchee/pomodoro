---
id: TASK-86
title: 'fix(copy): use neutral, first-person wording with no streaks'
status: Done
assignee:
  - '@Fullchee'
created_date: '2026-12-20T21:23:33Z'
updated_date: '2026-12-29T20:12:39Z'
field_updated_at:
  status: '2026-12-29T20:12:39.706Z'
  assignee: '2026-12-29T20:06:25.941Z'
  content: '2026-12-29T20:12:39.706Z'
labels:
  - ready-for-agent
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/86
workflow_history:
  - at: '2026-12-29T20:06:25Z'
    from: To Do
    status: In Progress
  - at: '2026-12-29T20:12:39Z'
    checked: {ac: [1, 2, 3]}
  - at: '2026-12-29T20:12:39Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** commands and failure words ("missed", "failed") add pressure and can set off demand avoidance (pushing back against imposed demands).

**Outcome:** UI copy is neutral and first-person.

**Why:** follows from the autonomy and anxiety findings; no study tested streaks in neurodivergent adults. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 7.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Grep the UI strings; replace commands with first-person wording ("Your planned break").
- [x] #2 No UI string says "missed" or "failed"; "Ran out of time" stays.
- [x] #3 No streak or score is added.
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
UI copy is neutral: warnings say "Your planned break starts in 5m", the lock says "Your intention ends the break", and problems are stated without commands. The CLI and activity log say "ran out of time" instead of "missed", and no UI string says "failed". Button and menu titles keep their verbs. No streak or score was added.
<!-- SECTION:FINAL_SUMMARY:END -->
