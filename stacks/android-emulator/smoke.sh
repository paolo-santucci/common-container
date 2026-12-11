# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/android-emulator/smoke.sh — checks for the headless emulator that
# stacks/android-emulator/bootstrap.sh installs. Without /dev/kvm the
# emulator cannot run: a warning (the container was created without
# --kvm). With /dev/kvm, a missing emulator, system image or AVD is a
# warning for the image alone and a failure from --project on, like the
# rest of the SDK.
#
# Option it adds to the smoke test:
#   --emulator   also boot the emulator, take a screenshot and stop it
#                (a few minutes). Fails when the emulator cannot run here.
#
# Configuration: as in stacks/android-emulator/config.sh. Sourced after
# lib/smoke.sh; call cc_android_emulator_smoke from cc_smoke_image.

# shellcheck source=stacks/android-emulator/config.sh
. "$(dirname "${BASH_SOURCE[0]}")/config.sh"

CC_ANDROID_EMULATOR_BOOT=0

cc_android_emulator_smoke_options() {
    case "$1" in
        --emulator) CC_ANDROID_EMULATOR_BOOT=1; CC_SHIFT=1 ;;
    esac
}

cc_android_emulator_smoke_usage() {
    cat <<'USAGE'
  --emulator   also boot the headless Android emulator, take a screenshot
               and stop it (a few minutes; needs /dev/kvm)
USAGE
}

CC_SMOKE_OPTION_HANDLERS+=(cc_android_emulator_smoke_options)
CC_SMOKE_USAGE_HANDLERS+=(cc_android_emulator_smoke_usage)

# cc_android_emulator_libraries: every shared library the headless emulator
# binaries link against is found (in the image or in the emulator's own
# lib64). A missing one means the image lacks a runtime package
# (install/android-emulator-runtime.sh).
cc_android_emulator_libraries() {
    local emu="$ANDROID_HOME/emulator" bin libdirs missing="" found=0
    libdirs=$(find "$emu/lib64" -type d 2>/dev/null | paste -sd: -)
    while IFS= read -r bin; do
        found=1
        missing+="$(LD_LIBRARY_PATH="$libdirs" ldd "$bin" 2>/dev/null | awk '/not found/ { print $1 }')"$'\n'
    done < <(find "$emu" -maxdepth 1 -type f -name emulator; \
             find "$emu/qemu" -type f -name 'qemu-system-x86_64-headless' 2>/dev/null)
    ((found)) || { echo "no emulator binary found in $emu"; return 1; }
    missing=$(sort -u <<<"$missing" | sed '/^$/d' | tr '\n' ' ')
    if [[ -n "$missing" ]]; then
        echo "libraries not found: $missing"
        return 1
    fi
}

# cc_android_emulator_png FILE: FILE is a PNG with a non-empty picture.
cc_android_emulator_png() {
    local magic width height
    [[ -s "$1" ]] || { echo "$1 is empty"; return 1; }
    magic=$(head -c 8 "$1" | od -An -tx1 | tr -d ' \n')
    [[ "$magic" == 89504e470d0a1a0a ]] || { echo "$1 is not a PNG"; return 1; }
    # The IHDR chunk: width and height, big-endian, at bytes 16 and 20.
    width=$((16#$(od -An -tx1 -j16 -N4 "$1" | tr -d ' \n')))
    height=$((16#$(od -An -tx1 -j20 -N4 "$1" | tr -d ' \n')))
    echo "PNG ${width}x${height}"
    ((width > 0 && height > 0))
}

# cc_android_emulator_boot_test: start, screenshot, stop, as an agent would.
cc_android_emulator_boot_test() {
    local shot="$CC_WORK/android-headless.png" was_running=0
    if android-headless status >/dev/null 2>&1; then
        was_running=1
        cc_warn "the emulator was already running: the boot test uses it and leaves it running"
    else
        cc_check "android-headless start boots $CC_ANDROID_EMULATOR_AVD" \
            android-headless start "$CC_ANDROID_EMULATOR_AVD"
    fi
    cc_check "android-headless status reports it booted" android-headless status
    cc_check "android-headless screenshot saves a PNG" android-headless screenshot "$shot"
    cc_check "the screenshot has a picture" cc_android_emulator_png "$shot"
    if ((was_running == 0)); then
        cc_check "android-headless stop" android-headless stop
    fi
}

cc_android_emulator_smoke() {
    local emulator
    cc_android_emulator_config
    emulator="$ANDROID_HOME/emulator/emulator"
    cc_section "Android emulator, headless"
    if command -v android-headless >/dev/null 2>&1; then
        cc_ok "android-headless on PATH"
    else
        cc_bad "android-headless" "android-headless is not on PATH: the image must link stacks/android-emulator/android-headless.sh into /usr/local/bin"
    fi
    if [[ ! -e /dev/kvm ]]; then
        if ((CC_ANDROID_EMULATOR_BOOT)); then
            cc_bad "KVM" "--emulator needs /dev/kvm: create the container with it (airtight-box --kvm, podman --device /dev/kvm)"
        else
            cc_warn "no /dev/kvm: the headless emulator cannot run here (create the container with --kvm to use it)"
        fi
        return 0
    fi
    if cc_android_kvm_usable; then
        cc_ok "/dev/kvm is usable"
    else
        cc_bad "KVM" "/dev/kvm is present but not usable by $(id -un) ($(stat -c '%U:%G %a' /dev/kvm))"
        return 0
    fi
    if [[ ! -x "$emulator" ]]; then
        cc_missing "Android emulator" "the emulator is not installed in $ANDROID_HOME yet: run '$CC_PROJECT-bootstrap'"
        ((CC_ANDROID_EMULATOR_BOOT)) && cc_bad "emulator boot" "--emulator: nothing to boot"
        return 0
    fi
    cc_check "emulator runs (-version)" "$emulator" -version
    cc_check "KVM acceleration usable (emulator -accel-check)" "$emulator" -accel-check
    cc_check "the headless emulator finds all its libraries" cc_android_emulator_libraries
    if [[ -d "$(cc_android_emulator_image_dir)" ]]; then
        cc_ok "system image installed: $CC_ANDROID_EMULATOR_IMAGE"
    else
        cc_missing "system image" "system image missing: $CC_ANDROID_EMULATOR_IMAGE (run '$CC_PROJECT-bootstrap')"
    fi
    if cc_android_emulator_list_avds | grep -qxF "$CC_ANDROID_EMULATOR_AVD"; then
        cc_ok "AVD $CC_ANDROID_EMULATOR_AVD exists"
    else
        cc_missing "AVD" "AVD $CC_ANDROID_EMULATOR_AVD missing (run '$CC_PROJECT-bootstrap')"
        ((CC_ANDROID_EMULATOR_BOOT)) && cc_bad "emulator boot" "--emulator: no AVD to boot"
        return 0
    fi
    if ((CC_ANDROID_EMULATOR_BOOT)); then
        cc_android_emulator_boot_test
    fi
}
