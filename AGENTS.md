# AGENTS.md

Playbook: `~/personal-projects/home/docs/playbooks/macos-swift-app.md`. Add lessons that apply to every project of this type there, not here.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `Fullchee/pomodoro`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one root `GLOSSARY.md` plus `docs/adr/`. See `docs/agents/domain.md`.

## Versioning

Every PR that changes the app bumps the version in `App/Info.plist`:

- **`CFBundleShortVersionString`**: semver from the PR's conventional commit type. `feat` bumps minor, `fix` and `perf` bump patch, a breaking change (`!`) bumps major. Skip it for `docs`, `chore`, `test`, `ci` and `style`.
- **`CFBundleVersion`**: add 1 whenever `CFBundleShortVersionString` changes.
