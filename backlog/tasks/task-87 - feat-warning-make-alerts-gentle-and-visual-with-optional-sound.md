---
id: TASK-87
title: 'feat(warning): make alerts gentle and visual, with optional sound'
status: Done
assignee:
  - '@Fullchee'
created_date: '2026-12-20T21:23:33Z'
updated_date: '2026-12-29T18:11:06Z'
field_updated_at:
  status: '2026-12-29T18:11:06.226Z'
  assignee: '2026-12-29T17:27:16.950Z'
  content: '2026-12-29T18:11:06.226Z'
labels:
  - ready-for-agent
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/87
workflow_history:
  - at: '2026-12-29T17:27:16Z'
    from: To Do
    status: In Progress
  - at: '2026-12-29T18:11:05Z'
    checked: {ac: [1, 2, 3]}
  - at: '2026-12-29T18:11:06Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** a sudden loud alert is hard on someone with low sensory tolerance, which is a core sign of autistic burnout.

**Outcome:** warnings escalate by size and position, and sound is optional.

**Why:** Raymaker et al. 2020. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 8.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The 5-minute, 1-minute and 10-second warnings grow in size or move closer to the centre, with no flashing.
- [x] #2 A setting turns warning sounds off; when on, sounds are soft.
- [x] #3 The warning schedule stays the same every time.
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Warnings grow and move towards the centre at 5 minutes, 1 minute and 10 seconds, without flashing. One soft chime plays at 1 minute; "Play warning sound" in the menu bar turns it off. The schedule is the same every time, and tests cover it.
<!-- SECTION:FINAL_SUMMARY:END -->
