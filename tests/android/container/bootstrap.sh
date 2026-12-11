#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2317,SC2329 # hooks are called by the framework
#
# container/bootstrap.sh — installed as `ccdroid-bootstrap`. The Android
# fixture of the common-container tests, and a working example of a project
# that gives its agents a headless emulator: the Android SDK
# (stacks/android-sdk), then the emulator, a system image and an AVD
# (stacks/android-emulator).

CC_PROJECT=ccdroid
CC_REPO_URL=https://github.com/paolo-santucci/common-container.git
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

cc_is_checkout() { [[ -f "$1/.ccdroid" ]]; }

# shellcheck source=lib/bootstrap.sh
. "$CC_ROOT/lib/bootstrap.sh"
# shellcheck source=stacks/android-sdk/bootstrap.sh
. "$CC_ROOT/stacks/android-sdk/bootstrap.sh"
# shellcheck source=stacks/android-emulator/bootstrap.sh
. "$CC_ROOT/stacks/android-emulator/bootstrap.sh"

# Nothing to build here: the SDK only needs platform-tools. The emulator
# keeps the stack's defaults (API 35, pixel_7, AVD headless-api35).
CC_ANDROID_PACKAGES=("platform-tools")

cc_project_steps() {
    cc_android_sdk_step
    cc_android_emulator_step
}

cc_bootstrap_main "$@"
