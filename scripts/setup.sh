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

# mise.toml pins shellcheck, shfmt and betterleaks
mise trust --yes
mise install

lefthook install

if ! security find-identity -v -p codesigning | grep -qE '"(Pomodoro Local Signing|Apple Development)'; then
  echo "No signing identity yet. \`just build\` needs one: see README.md#signing-identity." >&2
fi

echo "Setup done. Try: just test"
