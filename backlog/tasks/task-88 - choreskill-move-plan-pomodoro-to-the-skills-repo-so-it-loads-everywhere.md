---
id: TASK-88
title: 'chore(skill): move plan-pomodoro to the skills repo so it loads everywhere'
status: To Do
assignee: []
created_date: '2026-12-31T03:32:17Z'
labels:
  - needs-triage
dependencies: []
workflow_history:
  - at: '2026-12-31T03:32:17Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The `plan-pomodoro` skill lives in `.claude/skills/plan-pomodoro/`, so Claude loads it only in this repo. Focus time can be planned from any repo, because the skill only needs the `pomo` command. The owner decided on 2026-12-30 to keep it here for now. When picked up, move it to `Fullchee/skills`, which the `fz` plugin installs. That repo is public.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 /fz:plan-pomodoro loads in another repo that enables the fz plugin
- [ ] #2 The skill tells the user what to do when the pomo command is missing
- [ ] #3 The copy in .claude/skills/ is deleted, and README.md and docs/ point to the new location
<!-- AC:END -->
