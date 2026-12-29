---
id: TASK-84
title: 'feat(break): add a body check to the Break'
status: To Do
assignee: []
created_date: '2026-12-20T21:23:30Z'
updated_date: '2026-12-29T17:21:35Z'
field_updated_at:
  content: '2026-12-29T17:21:35.108Z'
labels:
  - ready-for-agent
dependencies:
  - TASK-83
references:
  - https://github.com/Fullchee/pomodoro/issues/84
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** body signals (thirst, hunger, needing the toilet, stiffness) are harder to notice in both autism and ADHD, so they often show up too late.

**Outcome:** the Break's rest screen asks "Water? Food? Toilet? Move?".

**Why:** Garfinkel et al. 2016; Göz Tebrizcik et al. 2025. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 5.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The four prompts show on the rest phase of the Break lock as plain text or tick boxes.
- [ ] #2 Ticks are optional and never block the Break from ending.
- [ ] #3 No score, streak or "missed" state.
<!-- AC:END -->
