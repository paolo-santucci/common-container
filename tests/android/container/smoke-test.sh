#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2317,SC2329 # hooks are called by the framework
#
# container/smoke-test.sh — installed as `ccdroid-smoke-test`. The Android
# fixture of the common-container tests: the SDK and the headless emulator.
# `ccdroid-smoke-test --emulator` also boots the emulator and takes a
# screenshot.

CC_PROJECT=ccdroid
CC_ENV_VARS=(JAVA_HOME)
CC_EXTRA_TOOLS=(java)
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

cc_is_checkout() { [[ -f "$1/.ccdroid" ]]; }

# shellcheck source=lib/smoke.sh
. "$CC_ROOT/lib/smoke.sh"
# shellcheck source=stacks/android-sdk/smoke.sh
. "$CC_ROOT/stacks/android-sdk/smoke.sh"
# shellcheck source=stacks/android-emulator/smoke.sh
. "$CC_ROOT/stacks/android-emulator/smoke.sh"

CC_ANDROID_PACKAGES=("platform-tools")

cc_smoke_image() {
    cc_android_sdk_smoke
    cc_android_emulator_smoke
}

cc_smoke_main "$@"
