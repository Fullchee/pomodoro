#!/usr/bin/env bash
# Bumps App/Info.plist from the conventional commits merged since its last version change.
# Prints the new version, or nothing when no commit warrants a bump.
set -euo pipefail

plist=App/Info.plist
semver_line='<string>[0-9]+\.[0-9]+\.[0-9]+</string>'
breaking_subject='^[a-z]+(\([^)]*\))?!'
feat_subject='^feat(\(|:)'
patch_subject='^(fix|perf)(\(|:)'

last=$(git log -1 --format=%H -G"$semver_line" -- "$plist")

level="none"
while IFS= read -r -d '' message; do
  subject=${message%%$'\n'*}
  if [[ $subject =~ $breaking_subject || $message == *$'\n'"BREAKING CHANGE:"* ]]; then
    level="major"
    break
  elif [[ $subject =~ $feat_subject ]]; then
    level="minor"
  elif [[ $subject =~ $patch_subject && $level == none ]]; then
    level="patch"
  fi
done < <(git log -z --no-merges --format=%B "$last"..HEAD)

[[ $level != none ]] || exit 0

current=$(sed -nE "/CFBundleShortVersionString/{n;s|.*<string>([^<]*)</string>.*|\1|p;}" "$plist")
build=$(sed -nE "/<key>CFBundleVersion</{n;s|.*<string>([^<]*)</string>.*|\1|p;}" "$plist")
IFS=. read -r major minor patch <<<"$current"
case $level in
major) next="$((major + 1)).0.0" ;;
minor) next="$major.$((minor + 1)).0" ;;
patch) next="$major.$minor.$((patch + 1))" ;;
esac

sed -i.bak -E "/CFBundleShortVersionString/{n;s|<string>[^<]*</string>|<string>$next</string>|;}" "$plist"
sed -i.bak -E "/<key>CFBundleVersion</{n;s|<string>[^<]*</string>|<string>$((build + 1))</string>|;}" "$plist"
rm "$plist.bak"
echo "$next"
