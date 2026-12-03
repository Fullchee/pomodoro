# Build and install (see README):
#   just install

# local: the self-signed "Pomodoro Local Signing" certificate. apple: your Personal Team's "Apple Development" identity.
# release: the self-signed certificate that signs GitHub releases, kept in CI secrets.
signing := "local"
sign_identity := if signing == "local" {
    "Pomodoro Local Signing"
} else if signing == "apple" {
    "Apple Development"
} else if signing == "release" {
    "Pomodoro Release Signing"
} else {
    error("signing must be local, apple or release, not " + signing)
}
app := "build/Pomodoro.app"
sign := 'codesign --force --options runtime --timestamp=none --sign "' + sign_identity + '"'

# List the recipes
default:
    @just --list

# Install the dev tools and git hooks (first time: run scripts/setup.sh, since it installs just)
setup:
    scripts/setup.sh

# Build and sign the app bundle and both helpers into build/
build: app helpers

# Build and sign build/Pomodoro.app
app: compile
    #!/usr/bin/env bash
    set -euo pipefail
    bin=$(swift build -c release --show-bin-path)
    rm -rf {{ app }}
    mkdir -p {{ app }}/Contents/MacOS {{ app }}/Contents/Resources
    cp "$bin/Pomodoro" {{ app }}/Contents/MacOS/Pomodoro
    cp App/Info.plist {{ app }}/Contents/Info.plist
    cp App/AppIcon.icns {{ app }}/Contents/Resources/AppIcon.icns
    {{ sign }} --entitlements App/Pomodoro.entitlements {{ app }}
    codesign --verify --strict {{ app }}

# Build and sign build/pomodorod and build/pomo
helpers: compile
    #!/usr/bin/env bash
    set -euo pipefail
    bin=$(swift build -c release --show-bin-path)
    cp "$bin/pomodorod" build/pomodorod
    cp "$bin/pomo" build/pomo
    {{ sign }} --identifier local.pomodoro.daemon build/pomodorod
    {{ sign }} --identifier local.pomodoro.cli build/pomo

# Re-render App/AppIcon.icns after editing App/AppIcon.svg (needs rsvg-convert)
icon:
    scripts/make-icon.sh

# Release build into .build, plus the build/ output folder
[private]
compile:
    swift build -c release
    mkdir -p build

# Run the Swift Testing suites
test:
    swift test

# Lint the install scripts and launchd plists without running them
check:
    mise x -- shellcheck scripts/*.sh
    mise x -- shfmt -d scripts
    plutil -lint launchd/*.plist App/Info.plist App/Pomodoro.entitlements

# Build, install build/ and walk through the macOS permissions. Only the copy step runs as root, so .build stays yours.
install: build
    scripts/install-wizard.sh

# Remove Pomodoro after the daemon allows it (asks for the settings password)
uninstall:
    sudo scripts/uninstall.sh

# Zip build/ into dist/ with SHA256SUMS for a GitHub release; the tag must match App/Info.plist
package tag: build
    scripts/package-release.sh {{ tag }}

# Delete build output
clean:
    rm -rf build .build dist
