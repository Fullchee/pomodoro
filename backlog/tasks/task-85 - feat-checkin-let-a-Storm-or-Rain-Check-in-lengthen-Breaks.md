---
id: TASK-85
title: 'feat(checkin): let a Storm or Rain Check-in lengthen Breaks'
status: Done
assignee:
  - '@Fullchee'
created_date: '2026-12-20T21:23:32Z'
updated_date: '2026-12-29T18:10:23Z'
field_updated_at:
  status: '2026-12-29T18:10:23.554Z'
  assignee: '2026-12-29T17:27:17.584Z'
  content: '2026-12-29T18:10:23.554Z'
labels:
  - ready-for-agent
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/85
workflow_history:
  - at: '2026-12-29T17:27:17Z'
    from: To Do
    status: In Progress
  - at: '2026-12-29T18:10:23Z'
    checked: {ac: [1, 2, 3, 4]}
  - at: '2026-12-29T18:10:23Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** the Storm or Rain cap shortens Work sessions on low-energy days, but Breaks stay the same length. Recovery needs both less load and more rest.

**Outcome:** on a Day whose newest Check-in is Storm or Rain, Breaks get longer.

**Why:** Raymaker et al. 2020, autistic burnout. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 6.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 A setting adds minutes to every Break on a Storm or Rain Day (default +5).
- [x] #2 It stacks with Break scaling (#82) if that lands first.
- [x] #3 The Break lock says why the Break is longer.
- [x] #4 Unit tests cover a Storm Day, a Rain Day and a clear Day.
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Breaks after a Storm or Rain Check-in are longer by stormOrRainExtraBreakMinutes (default 5), on top of the scaled Break length. The Break lock names the Check-in that lengthened it.
<!-- SECTION:FINAL_SUMMARY:END -->
