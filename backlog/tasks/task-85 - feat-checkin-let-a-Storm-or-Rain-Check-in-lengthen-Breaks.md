---
id: TASK-85
title: 'feat(checkin): let a Storm or Rain Check-in lengthen Breaks'
status: To Do
assignee: []
created_date: '2026-12-20T21:23:32Z'
updated_date: '2026-12-29T17:21:34Z'
field_updated_at:
  content: '2026-12-29T17:21:34.560Z'
labels:
  - ready-for-agent
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/85
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** the Storm or Rain cap shortens Work sessions on low-energy days, but Breaks stay the same length. Recovery needs both less load and more rest.

**Outcome:** on a Day whose newest Check-in is Storm or Rain, Breaks get longer.

**Why:** Raymaker et al. 2020, autistic burnout. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 6.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A setting adds minutes to every Break on a Storm or Rain Day (default +5).
- [ ] #2 It stacks with Break scaling (#82) if that lands first.
- [ ] #3 The Break lock says why the Break is longer.
- [ ] #4 Unit tests cover a Storm Day, a Rain Day and a clear Day.
<!-- AC:END -->
