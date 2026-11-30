#!/usr/bin/env bash
# Removes Pomodoro after the daemon allows it. Run as: sudo make uninstall.
set -euo pipefail

die() { echo "uninstall: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run with sudo: sudo make uninstall"
user_uid=${SUDO_UID:-}
[[ -n $user_uid ]] || die "run through sudo from your own login, so the relauncher unloads for you"
[[ -x /usr/local/bin/pomo ]] || die "/usr/local/bin/pomo is missing; removing files by hand is tamper triggers 2 and 3"

# The daemon asks for the settings password and refuses during a break.
/usr/local/bin/pomo uninstall || die "the daemon refused, so nothing was removed"

launchctl bootout "gui/$user_uid/local.pomodoro.app" 2>/dev/null || true
launchctl bootout system/local.pomodoro.daemon 2>/dev/null || true
rm -f /Library/LaunchAgents/local.pomodoro.app.plist /Library/LaunchDaemons/local.pomodoro.daemon.plist
rm -f /Library/PrivilegedHelperTools/pomodorod /usr/local/bin/pomo
rm -rf /Applications/Pomodoro.app

# The config keeps the password hash, so a reinstall can't reset it.
echo "Uninstalled. Kept /Library/Application Support/Pomodoro (settings, password hash, timeline)."
