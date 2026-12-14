#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Generate Flutter's version-matched Android Gradle wrapper and resources.
# Existing tracked Android files (manifest and activity) take precedence.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
flutter create --no-pub --platforms=android --org com.lifemanager --project-name life_manager "$tmp/life_manager"
mkdir -p android
cp -rn "$tmp/life_manager/android/." android/
chmod +x android/gradlew
