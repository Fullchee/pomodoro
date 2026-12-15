# AGENTS.md

Playbook: `~/personal-projects/home/docs/playbooks/macos-swift-app.md`. Add lessons that apply to every project of this type there, not here.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `Fullchee/pomodoro`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one root `GLOSSARY.md`. ADRs go in `docs/adr/`, which holds none yet. See `docs/agents/domain.md`.

## Landing changes

Push finished work straight to `main`; do not open a PR. This overrides any global "land through PRs" rule: this repo's `Require CI` ruleset is disabled. Work in a worktree off `origin/main`, run `just test`, then `git push origin HEAD:main`.

## Versioning

Never edit the version in `App/Info.plist`: after each push to `main`, the `Bump version` workflow opens a `chore/bump-version` PR (logic in `scripts/bump-version.sh`).
