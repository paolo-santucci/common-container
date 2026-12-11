#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/gradle/seed.sh DIR — download the Gradle distribution the wrapper
# in DIR pins (DIR/gradlew and DIR/gradle/wrapper) into the seed
# /opt/gradle-seed (created for the development user), keeping only the
# distribution. The bootstrap copies it into ~/.gradle, so the first build
# does not fetch ~200 MB. Project dependencies change too often to bake in.
# Run as the development user.
set -euo pipefail
cd "$1"
[[ -e settings.gradle.kts || -e settings.gradle ]] || touch settings.gradle.kts
GRADLE_USER_HOME=/opt/gradle-seed ./gradlew --no-daemon --version
find /opt/gradle-seed -mindepth 1 -maxdepth 1 ! -name wrapper -exec rm -rf {} +
