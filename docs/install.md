# Install, release and uninstall

## What `just install` does

Set up, build and install: `just install`, as yourself, in a terminal where you can type. On a new clone, run `./setup.sh` instead, because it installs `just`. The script is safe to run again. It installs the tools with Homebrew and mise and the lefthook git hooks, then runs `just build`. Next it runs the install script with `sudo`, which copies `build/`, writes root-owned plists and runs `launchctl bootstrap`. It refuses during a break. The script then checks that Pomodoro is on in System Settings → Privacy & Security → Device Control and Data Access (Accessibility before macOS 27), and the same for Calendars. It opens a pane only when Pomodoro is off there. It then runs the menu's **Check lock** itself and shows any failure. Last, it opens the Jira and Todoist token pages and asks you to paste each token. Press Enter at a token prompt to skip that service.

## Signing identity

The lock's key event tap needs Device Control and Data Access (Accessibility before macOS 27). macOS ties that grant to the app's code signature. An ad-hoc signature changes on every build, so each rebuild silently drops the grant and the lock check fails with "tap is off".

Use one stable local identity for every build. No paid Apple Developer account is needed. Pick one:

1. **Self-signed certificate**: `setup.sh` creates `Pomodoro Local Signing` in your login keychain. Then `security find-identity -p codesigning` lists it. macOS marks it not trusted, but `codesign` uses it, and the signature names its hash.
2. **Free Personal Team**: sign in with your Apple ID in Xcode → Settings → Accounts. Use the `Apple Development: …` identity it creates.

`just build` signs with `Pomodoro Local Signing`. For the Personal Team identity, run `just signing=apple setup` (or `build`).

## From a GitHub release

Each release has `Pomodoro-vX.Y.Z-macos-arm64.zip` and `SHA256SUMS`. CI builds them from the tag and signs them with the "Pomodoro Release Signing" certificate. The Device Control grant then carries over between releases.

```sh
gh release download vX.Y.Z -R Fullchee/pomodoro
shasum -a 256 -c SHA256SUMS
gh attestation verify Pomodoro-vX.Y.Z-macos-arm64.zip --repo Fullchee/pomodoro
ditto -x -k Pomodoro-vX.Y.Z-macos-arm64.zip .
cd Pomodoro-vX.Y.Z-macos-arm64 && ./setup.sh
```

The app is not notarized. If you download the zip in a browser instead, macOS blocks the first launch. Open System Settings → Privacy & Security and click Open Anyway.

To cut a release, merge the open "bump version" PR, then push a tag that matches `App/Info.plist`: `git tag v0.2.0 && git push origin v0.2.0`. `just package v0.2.0` builds the same zip locally.

## Uninstall

`just uninstall` asks the daemon first. It needs the settings password and refuses during a break. It keeps `/Library/Application Support/Pomodoro`, so a reinstall can't reset the password. If `config.json` is deleted or corrupted after a password was set, the daemon locks every settings change and logs tamper trigger 10. Only removing that whole folder by hand clears it, and the stopped health pings tell the holder.
