# AGENTS.md

Playbook: `~/personal-projects/home/docs/playbooks/macos-swift-app.md`. Add lessons that apply to every project of this type there, not here.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `Fullchee/pomodoro`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one root `GLOSSARY.md` plus `docs/adr/`. See `docs/agents/domain.md`.

## Merging

Push finished work straight to `main`. Do not open a PR. Work in a worktree off `origin/main`, then `git push origin HEAD:main`.

## Versioning

Never edit the version in `App/Info.plist` in a PR: the `Bump version` workflow opens one PR (`chore/bump-version`) after merges to `main`. `scripts/bump-version.sh` picks the bump from the conventional commits since the last version change.

- **`CFBundleShortVersionString`**: `feat` bumps minor, `fix` and `perf` bump patch, a breaking change (`!`) bumps major. `docs`, `chore`, `test`, `ci` and `style` do not bump.
- **`CFBundleVersion`**: add 1 whenever `CFBundleShortVersionString` changes.
- The workflow needs a `BUMP_TOKEN` repo secret (a PAT with Contents and Pull requests write), so CI runs on the bump PR.

## Landing changes

Merge finished work straight into `main` and push; do not open or wait on a PR. Run the tests locally first, since nothing gates `main`.
