#!/bin/sh
# Xcode Cloud only. Runs after Apple clones the repo, before it builds.
# The .xcodeproj is not in git (XcodeGen makes it from project.yml), so make it here.
# Xcode Cloud signs by itself, so swap the hand-made profile names the GitHub
# release workflow uses for the team id. Nothing in git changes.
set -eu
ROOT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$ROOT/."
command -v xcodegen >/dev/null 2>&1 || brew install xcodegen
if [ ! -d vendor/whisper.cpp/build-apple ]; then
  git submodule update --init --recursive
  command -v cmake >/dev/null 2>&1 || brew install cmake
  (cd vendor/whisper.cpp && chmod +x build-xcframework.sh && ./build-xcframework.sh)
fi
sed -i '' -E "s/^([[:space:]]*)PROVISIONING_PROFILE_SPECIFIER:.*$/\\1DEVELOPMENT_TEAM: ${CI_TEAM_ID:-U5RH897WA9}/" project.yml
xcodegen generate
# Xcode Cloud will not fetch Swift packages unless a Package.resolved file sits
# inside the project, and XcodeGen does not write one. Copy in the pinned one.
mkdir -p MultilingualWhisper.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
cp ci_scripts/Package.resolved.json MultilingualWhisper.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
