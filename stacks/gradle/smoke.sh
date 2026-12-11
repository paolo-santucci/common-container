# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/gradle/smoke.sh — cc_gradle_smoke: the seeded Gradle distribution
# and its copy in the user's Gradle home. Sourced after lib/smoke.sh.

cc_gradle_smoke() {
    cc_section "Gradle"
    cc_seed_smoke "Gradle distribution" /opt/gradle-seed/wrapper/dists \
        "${GRADLE_USER_HOME:-$HOME/.gradle}/wrapper/dists"
}
