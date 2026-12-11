# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/gradle/bootstrap.sh — cc_gradle_seed_step: copy the Gradle
# distribution seeded by stacks/gradle/seed.sh into the user's Gradle home.
# Sourced after lib/bootstrap.sh.

cc_gradle_seed_step() {
    cc_step "Gradle distribution"
    cc_seed_step "Gradle distribution" /opt/gradle-seed/wrapper/dists \
        "${GRADLE_USER_HOME:-$HOME/.gradle}/wrapper/dists"
}
