# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/android-emulator/config.sh — the settings shared by the bootstrap
# step and the smoke test of the headless emulator. Sourced by
# stacks/android-emulator/bootstrap.sh and smoke.sh; projects set the
# variables below (in both scripts, like CC_ANDROID_PACKAGES) and never call
# this file directly.
#
#   CC_ANDROID_EMULATOR_API     API level of the system image (default 35)
#   CC_ANDROID_EMULATOR_IMAGE   sdkmanager package of the system image
#                               (default system-images;android-<API>;google_apis;x86_64)
#   CC_ANDROID_EMULATOR_AVD     name of the AVD (default headless-api<API>)
#   CC_ANDROID_EMULATOR_DEVICE  avdmanager device profile (default pixel_7)

# cc_android_emulator_config: fill in the settings the project left unset.
# Called by the step and the smoke test, after the project script has set
# its values.
cc_android_emulator_config() {
    CC_ANDROID_EMULATOR_API="${CC_ANDROID_EMULATOR_API:-35}"
    CC_ANDROID_EMULATOR_IMAGE="${CC_ANDROID_EMULATOR_IMAGE:-system-images;android-$CC_ANDROID_EMULATOR_API;google_apis;x86_64}"
    CC_ANDROID_EMULATOR_AVD="${CC_ANDROID_EMULATOR_AVD:-headless-api$CC_ANDROID_EMULATOR_API}"
    CC_ANDROID_EMULATOR_DEVICE="${CC_ANDROID_EMULATOR_DEVICE:-pixel_7}"
    ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
}

# cc_android_kvm_usable: /dev/kvm is a device this user can open.
cc_android_kvm_usable() { [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; }

# cc_android_emulator_list_avds: the AVD names, one per line.
cc_android_emulator_list_avds() {
    "${ANDROID_HOME:?}/emulator/emulator" -list-avds 2>/dev/null
}

# cc_android_emulator_image_dir: where sdkmanager puts the system image.
cc_android_emulator_image_dir() {
    printf '%s/%s' "${ANDROID_HOME:?}" "${CC_ANDROID_EMULATOR_IMAGE//;//}"
}
