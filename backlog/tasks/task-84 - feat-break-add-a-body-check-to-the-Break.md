---
id: TASK-84
title: 'feat(break): add a body check to the Break'
status: Done
assignee:
  - '@Fullchee'
created_date: '2026-12-20T21:23:30Z'
updated_date: '2026-12-29T20:36:59Z'
field_updated_at:
  status: '2026-12-29T20:36:59.054Z'
  assignee: '2026-12-29T20:34:50.739Z'
  content: '2026-12-29T20:36:59.054Z'
labels:
  - ready-for-agent
dependencies:
  - TASK-83
references:
  - https://github.com/Fullchee/pomodoro/issues/84
workflow_history:
  - at: '2026-12-29T20:34:50Z'
    from: To Do
    status: In Progress
  - at: '2026-12-29T20:36:58Z'
    checked: {ac: [1, 2, 3]}
  - at: '2026-12-29T20:36:59Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** body signals (thirst, hunger, needing the toilet, stiffness) are harder to notice in both autism and ADHD, so they often show up too late.

**Outcome:** the Break's rest screen asks "Water? Food? Toilet? Move?".

**Why:** Garfinkel et al. 2016; Göz Tebrizcik et al. 2025. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 5.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The four prompts show on the rest phase of the Break lock as plain text or tick boxes.
- [x] #2 Ticks are optional and never block the Break from ending.
- [x] #3 No score, streak or "missed" state.
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
The rest phase of the Break lock shows "Water? Food? Toilet? Move?" as plain text under the suggestion. It takes no answer, so it never blocks the Break and nothing is scored or missed.
<!-- SECTION:FINAL_SUMMARY:END -->
