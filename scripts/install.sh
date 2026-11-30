#!/usr/bin/env bash
# Installs Pomodoro from build/. Run as: sudo make install (after `make all` as yourself).
set -euo pipefail

die() { echo "install: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run with sudo: sudo make install"
user_uid=${SUDO_UID:-}
[[ -n $user_uid ]] || die "run through sudo from your own login, so the relauncher loads for you"
for built in build/Pomodoro.app build/pomodorod build/pomo; do
  [[ -e $built ]] || die "$built is missing; run 'make all SIGN_IDENTITY=...' as yourself first"
done

# An upgrade restarts the app, which would lift a running lock.
if [[ -x /usr/local/bin/pomo ]] && /usr/local/bin/pomo status --json 2>/dev/null | grep -q '"phase" : "break"'; then
  die "not during a break; try again after it"
fi

launchctl bootout "gui/$user_uid/local.pomodoro.app" 2>/dev/null || true
launchctl bootout system/local.pomodoro.daemon 2>/dev/null || true

install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools "/Library/Application Support/Pomodoro" /usr/local/bin
install -o root -g wheel -m 755 build/pomodorod /Library/PrivilegedHelperTools/pomodorod
install -o root -g wheel -m 755 build/pomo /usr/local/bin/pomo
rm -rf /Applications/Pomodoro.app
ditto build/Pomodoro.app /Applications/Pomodoro.app
chown -R root:wheel /Applications/Pomodoro.app
install -o root -g wheel -m 644 launchd/local.pomodoro.daemon.plist /Library/LaunchDaemons/local.pomodoro.daemon.plist
install -o root -g wheel -m 644 launchd/local.pomodoro.app.plist /Library/LaunchAgents/local.pomodoro.app.plist

# A job disabled earlier stays disabled across bootstrap, so enable both first.
launchctl enable system/local.pomodoro.daemon
launchctl enable "gui/$user_uid/local.pomodoro.app"
launchctl bootstrap system /Library/LaunchDaemons/local.pomodoro.daemon.plist
launchctl bootstrap "gui/$user_uid" /Library/LaunchAgents/local.pomodoro.app.plist

echo "Installed. Next: grant Accessibility to Pomodoro, then the holder runs 'pomo settings set-password', 'pomo settings set-alerts' and 'pomo settings set-journal'."
