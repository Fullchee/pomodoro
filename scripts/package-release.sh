#!/usr/bin/env bash
# Packages build/ into dist/ as a release zip plus SHA256SUMS. Run after: just signing=release build
set -euo pipefail

die() {
  echo "package-release: $*" >&2
  exit 1
}

tag=${1:-}
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: $0 vX.Y.Z"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' App/Info.plist)
[[ $tag == "v$version" ]] || die "tag $tag does not match App/Info.plist version $version"
for built in build/Pomodoro.app build/pomodorod build/pomo; do
  [[ -e $built ]] || die "$built is missing; run 'just signing=release build' first"
done

name="Pomodoro-$tag-macos-$(uname -m)"
stage="dist/$name"
rm -rf dist
mkdir -p "$stage/build" "$stage/scripts"

# The zip mirrors the repo layout, so the install scripts run unchanged from the unzipped folder.
ditto build/Pomodoro.app "$stage/build/Pomodoro.app"
cp build/pomodorod build/pomo "$stage/build/"
cp -R launchd "$stage/launchd"
cp scripts/install.sh scripts/install-wizard.sh scripts/uninstall.sh "$stage/scripts/"

# Signatures live inside the binaries and _CodeSignature, so local xattrs (._ files) stay out of the zip.
(cd dist && ditto -c -k --norsrc --noextattr --keepParent "$name" "$name.zip" && shasum -a 256 "$name.zip" >SHA256SUMS)
rm -rf "$stage"
cat dist/SHA256SUMS
