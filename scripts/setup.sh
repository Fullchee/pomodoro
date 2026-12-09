#!/usr/bin/env bash
# Installs the tools to build, test and lint Pomodoro, then the git hooks. Safe to run again.
set -euo pipefail

cd "$(dirname "$0")/.."

# swift and swift-format ship with Xcode, not the Command Line Tools alone
if ! xcrun --find swift-format >/dev/null 2>&1; then
  echo "Install Xcode from the App Store, then run: sudo xcode-select -s /Applications/Xcode.app" >&2
  exit 1
fi

if ! command -v brew >/dev/null; then
  echo "Install Homebrew first: https://brew.sh" >&2
  exit 1
fi

# librsvg gives rsvg-convert for `just icon`
brew install just mise lefthook swiftlint librsvg

mise trust --yes
mise install

lefthook install

# no -v: the self-signed certificate is untrusted, which codesign accepts
if ! security find-identity -p codesigning | grep -q '"Pomodoro Local Signing"'; then
  certdir=$(mktemp -d)
  trap 'rm -rf "$certdir"' EXIT
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -subj "/CN=Pomodoro Local Signing" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    -keyout "$certdir/key.pem" -out "$certdir/cert.pem" 2>/dev/null
  security import "$certdir/key.pem" -k login.keychain-db -T /usr/bin/codesign
  security import "$certdir/cert.pem" -k login.keychain-db
  echo "Created the \"Pomodoro Local Signing\" certificate in your login keychain."
fi

echo "Setup done. Try: just test"

# The app keeps each token in the login Keychain, so only you can paste it, from the menu bar.
cat <<'EOF'

Manual steps after `just install`: connect Jira and Todoist for the break lock's lists.

Jira:
  1. Create an API token: https://id.atlassian.com/manage-profile/security/api-tokens
  2. Click the Pomodoro menu bar item, then "Connect Jira…".
  3. Type your site (https://<name>.atlassian.net), your Atlassian email and the token.

Todoist:
  1. Copy the API token: https://app.todoist.com/app/settings/integrations/developer
  2. Click the Pomodoro menu bar item, then "Connect Todoist…".
  3. Paste the token.

Each dialog shows how many items it found, or why it failed.
EOF

# setup.sh is safe to run again, so it asks before opening tabs each time.
if [[ -t 0 ]]; then
  read -r -p "Open both token pages in your browser now? [y/N] " answer
  if [[ $answer == [yY]* ]]; then
    open "https://id.atlassian.com/manage-profile/security/api-tokens"
    open "https://app.todoist.com/app/settings/integrations/developer"
  fi
fi
