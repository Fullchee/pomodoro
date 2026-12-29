---
id: TASK-87
title: 'feat(warning): make alerts gentle and visual, with optional sound'
status: To Do
assignee: []
created_date: '2026-12-20T21:23:33Z'
updated_date: '2026-12-29T17:21:33Z'
field_updated_at:
  content: '2026-12-29T17:21:33.531Z'
labels:
  - ready-for-agent
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/87
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** a sudden loud alert is hard on someone with low sensory tolerance, which is a core sign of autistic burnout.

**Outcome:** warnings escalate by size and position, and sound is optional.

**Why:** Raymaker et al. 2020. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 8.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The 5-minute, 1-minute and 10-second warnings grow in size or move closer to the centre, with no flashing.
- [ ] #2 A setting turns warning sounds off; when on, sounds are soft.
- [ ] #3 The warning schedule stays the same every time.
<!-- AC:END -->
