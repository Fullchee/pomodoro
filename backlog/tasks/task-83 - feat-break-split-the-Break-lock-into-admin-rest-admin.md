---
id: TASK-83
title: 'feat(break): split the Break lock into admin, rest, admin'
status: Done
assignee:
  - '@Fullchee'
created_date: '2026-12-20T21:23:16Z'
updated_date: '2026-12-29T20:34:21Z'
field_updated_at:
  status: '2026-12-29T20:34:21.635Z'
  assignee: '2026-12-29T20:19:59.579Z'
  labels: '2026-12-29T20:19:34.364Z'
  content: '2026-12-29T20:34:21.635Z'
labels:
  - ready-for-agent
dependencies: []
references:
  - https://github.com/Fullchee/pomodoro/issues/83
workflow_history:
  - at: '2026-12-29T20:19:59Z'
    from: To Do
    status: In Progress
  - at: '2026-12-29T20:34:21Z'
    checked: {ac: [1, 2, 3, 4, 5]}
  - at: '2026-12-29T20:34:21Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Problem:** the Break lock shows the Day timeline, Stand-up note and calendar form for the whole Break. That is work during the Break, and work during time off goes with less mental switch-off.

**Outcome:** the Break has three phases: review at the start, a calm screen in the middle, the Intention at the end.

**Why:** Wendsche & Lohmann-Haislah 2017; Kang & Kurtzberg 2019. See the [research note](https://github.com/Fullchee/pomodoro/blob/main/docs/research/adhd-autism-transitions-and-breaks.md#design-implications-for-this-app), item 4.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Start: the Day timeline, Stand-up note, Check-in and "Did you do it?" review show until you press "Rest" (or after 2 minutes).
- [x] #2 Middle: a low-stimulus screen with the time left and one suggestion (stand up, look outside, drink water).
- [x] #3 Middle: a small "Stand-up note" button brings the note back onto the shield; the lock and its kiosk options stay as strong as today.
- [x] #4 End: in the last minute, the Intention field and the two extend buttons show; the existing "holds until an Intention is set" rule stays.
- [x] #5 A Check-in or review left unanswered when the middle phase starts carries into the end phase.
<!-- AC:END -->

## Comments

<!-- COMMENTS:BEGIN -->
author: @Fullchee
created: 2026-12-29T17:21:36Z

---

From GitHub, 2026-12-21:

Paused before building: one criterion conflicts with the lock spec, and a person owns that call.

**Conflict:** "The Stand-up note stays reachable from the menu bar during the middle phase."
- The Break lock hides the menu bar (`hideMenuBar` kiosk option, `docs/spec/pomodoro-lock.md`).
- The shield windows sit at `CGShieldingWindowLevel` over the full screen, menu bar included.
- The Hyper-K panel floats below the shield, and the key filter drops the shortcut.

So the menu bar can't reach the note during any Break today.

**Questions**
1. Which way should the note stay reachable in the middle phase?
   - **A (suggested):** a small "Stand-up note" button on the calm screen brings the note back onto the shield. The lock stays as strong as today.
   - **B:** uncover the menu bar during the middle phase. This weakens the kiosk rules and needs a spec change.
2. Where do the "Did you do it?" review and the two extend buttons go? Suggested: review at the start, extend buttons at the end with the Intention.
3. If you press "Rest" or 2 minutes pass with the Check-in or review unanswered, do they carry into the end phase, or drop? Suggested: carry into the end phase.

---

author: @Fullchee
created: 2026-12-29T20:19:34Z

---

Decided by the owner on 2026-12-29, all three as suggested:
1. A "Stand-up note" button on the calm screen replaces menu bar access.
2. The review shows at the start; the extend buttons show at the end with the Intention.
3. An unanswered Check-in or review carries into the end phase.

The acceptance criteria now say this.

---
<!-- COMMENTS:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
The Break lock has three phases: review (until Rest is pressed or 2 minutes pass), a calm rest screen with the time left, one suggestion and a Stand-up note button, and the Intention with both extend buttons in the last minute. An unanswered Check-in or review carries into the Intention phase. The lock is equally strong in every phase.
<!-- SECTION:FINAL_SUMMARY:END -->
