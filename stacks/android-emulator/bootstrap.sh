# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/android-emulator/bootstrap.sh — a headless Android emulator in the
# project's own container, for coding agents: they start it, install the
# app, take screenshots and run instrumented tests without a window
# (docs/android-headless-emulator.md). The windowed emulator, with the GPU,
# stays in the android-dev-support distrobox.
#
# The emulator and the system image are Android SDK packages: like the rest
# of the SDK they are installed into ANDROID_HOME, only after the licences
# are accepted (stacks/android-sdk). They need /dev/kvm (airtight-box
# --kvm): without it this step downloads nothing and says how to get it.
#
# Configuration: CC_ANDROID_EMULATOR_API, _IMAGE, _AVD, _DEVICE
# (stacks/android-emulator/config.sh).
#
# Options it adds to the bootstrap:
#   --skip-android-emulator   do not install the emulator or create the AVD
#
# Sourced after lib/bootstrap.sh and stacks/android-sdk/bootstrap.sh; call
# cc_android_emulator_step after cc_android_sdk_step.

# shellcheck source=stacks/android-emulator/config.sh
. "$(dirname "${BASH_SOURCE[0]}")/config.sh"

CC_ANDROID_EMULATOR_SKIP=0

cc_android_emulator_options() {
    case "$1" in
        --skip-android-emulator) CC_ANDROID_EMULATOR_SKIP=1; CC_SHIFT=1 ;;
    esac
}

cc_android_emulator_usage() {
    cat <<'USAGE'
  --skip-android-emulator
                       do not install the headless Android emulator, its
                       system image or its virtual device
USAGE
}

CC_OPTION_HANDLERS+=(cc_android_emulator_options)
CC_USAGE_HANDLERS+=(cc_android_emulator_usage)

# cc_android_emulator_step: the emulator and the system image (when
# missing), then the AVD (when missing).
cc_android_emulator_step() {
    local sdkmanager avdmanager installed pkg out missing=()
    cc_android_emulator_config
    cc_step "Android emulator, headless ($CC_ANDROID_EMULATOR_AVD)"
    if ((CC_ANDROID_EMULATOR_SKIP)); then
        cc_info "skipped (--skip-android-emulator)"
        return 0
    fi
    if [[ ! -e /dev/kvm ]]; then
        cc_todo "no /dev/kvm in this container: the headless emulator needs it. Recreate the box with the same name and image plus --kvm (airtight-box keeps the home), or pass --skip-android-emulator"
        return 0
    fi
    if ! cc_android_kvm_usable; then
        cc_todo "/dev/kvm is not usable by $(id -un) ($(stat -c '%U:%G %a' /dev/kvm)): on the host it must be readable and writable by your user"
        return 0
    fi
    sdkmanager=$(cc_android_sdkmanager)
    avdmanager="$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager"
    if [[ ! -x "$sdkmanager" ]] || ! cc_android_licences_accepted; then
        cc_info "skipped: the Android SDK and its licences come first (see the Android SDK step)"
        return 0
    fi

    installed=$("$sdkmanager" --list_installed 2>/dev/null \
        | awk -F'|' 'NF > 1 { gsub(/[[:space:]]/, "", $1); print $1 }')
    for pkg in platform-tools emulator "$CC_ANDROID_EMULATOR_IMAGE"; do
        grep -qxF -- "$pkg" <<<"$installed" || missing+=("$pkg")
    done
    if [[ ${#missing[@]} -eq 0 ]]; then
        cc_info "emulator and system image present ($CC_ANDROID_EMULATOR_IMAGE)"
    else
        cc_info "installing: ${missing[*]} (the system image is over 1 GB)"
        if ! "$sdkmanager" --install "${missing[@]}" </dev/null >/dev/null; then
            cc_error "sdkmanager could not install ${missing[*]} (network? disk space?)"
            return 0
        fi
        cc_info "installed"
    fi

    if cc_android_emulator_list_avds | grep -qxF "$CC_ANDROID_EMULATOR_AVD"; then
        cc_info "AVD $CC_ANDROID_EMULATOR_AVD exists"
    # avdmanager asks whether to create a custom hardware profile, and
    # prints a harmless "Could not load devices from .../devices.xml".
    elif out=$(echo no | "$avdmanager" create avd -n "$CC_ANDROID_EMULATOR_AVD" \
                -k "$CC_ANDROID_EMULATOR_IMAGE" -d "$CC_ANDROID_EMULATOR_DEVICE" 2>&1) \
            && cc_android_emulator_list_avds | grep -qxF "$CC_ANDROID_EMULATOR_AVD"; then
        cc_info "created AVD $CC_ANDROID_EMULATOR_AVD ($CC_ANDROID_EMULATOR_IMAGE on $CC_ANDROID_EMULATOR_DEVICE)"
    else
        cc_error "could not create the AVD $CC_ANDROID_EMULATOR_AVD:"
        cc_show_tail "$out" 8
        return 0
    fi
    cc_info "start it with 'android-headless start', take a screenshot with 'android-headless screenshot'"
}
