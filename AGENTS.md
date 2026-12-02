# AGENTS.md

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `Fullchee/pomodoro`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one root `GLOSSARY.md` plus `docs/adr/`. See `docs/agents/domain.md`.

## Failure log

### GitHub

- Merge PRs with `gh pr merge --squash`: the repo blocks merge commits, and a plain `gh pr merge --merge` hung for 30 minutes on #26.
