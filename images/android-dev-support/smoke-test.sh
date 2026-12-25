#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2317,SC2329 # hooks and helpers are called by the framework
#
# images/android-dev-support/smoke-test.sh — installed as
# `android-dev-support-smoke-test`. The image (tools, the libraries the
# emulator and its Qt front end load) and, once the bootstrap has run, the
# SDK, the AVDs, KVM, the GPU the emulator will use and Android Studio.
# Everything the bootstrap installs is a warning when missing.

CC_PROJECT=android-dev-support
CC_ENV_VARS=()
CC_EXTRA_TOOLS=(java glxinfo vulkaninfo curl unzip)
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

# There is no project checkout in this box.
cc_is_checkout() { return 1; }

# shellcheck source=lib/smoke.sh
. "$CC_ROOT/lib/smoke.sh"
# shellcheck source=stacks/android-sdk/smoke.sh
. "$CC_ROOT/stacks/android-sdk/smoke.sh"

CC_ANDROID_PACKAGES=("platform-tools" "emulator")

# The emulator's Qt platform plugin must find every library it links
# against; a missing one is the "could not load the Qt platform plugin xcb"
# failure.
qt_xcb_links() {
    local emu="$ANDROID_HOME/emulator" plugin libdirs missing
    local -a qpa
    # The layout changes between emulator releases: look for the plugin.
    # (libqxcbAndroidEmu.so in emulator 37, libqxcb.so before).
    plugin=$(find "$emu" -name 'libqxcb*.so*' -path '*/platforms/*' 2>/dev/null | head -n 1)
    if [[ -z "$plugin" ]]; then
        echo "no Qt xcb platform plugin (libqxcb.so) under $emu; platform plugins found:"
        find "$emu" -path '*/platforms/*' 2>/dev/null | head -n 5
        return 1
    fi
    libdirs=$(find "$emu" -name '*.so*' -printf '%h\n' 2>/dev/null | sort -u | paste -sd:)
    mapfile -t qpa < <(find "$emu" -name 'libQt*XcbQpa*.so*' 2>/dev/null)
    missing=$(LD_LIBRARY_PATH="$libdirs" ldd "$plugin" "${qpa[@]}" 2>/dev/null | grep 'not found' | sort -u)
    [[ -z "$missing" ]] || { echo "$missing"; return 1; }
}

cc_smoke_image() {
    local emulator avds studio renderer
    cc_android_sdk_smoke
    cc_section "Emulator"
    emulator="${ANDROID_HOME:-$HOME/Android/Sdk}/emulator/emulator"
    if ((CC_SKIP_ANDROID)); then
        cc_skip "emulator and AVDs (--skip-android)"
    elif [[ ! -x "$emulator" ]]; then
        cc_warn "the emulator is not installed yet: run android-dev-support-bootstrap"
    else
        cc_check "emulator runs (-version)" "$emulator" -version
        cc_check "the Qt xcb plugin finds all its libraries" qt_xcb_links
        avds=$("$emulator" -list-avds 2>/dev/null | tr '\n' ' ')
        if [[ -n "${avds// /}" ]]; then
            cc_ok "AVDs: $avds"
        else
            cc_warn "no AVD yet: run android-dev-support-bootstrap (or create one in Android Studio)"
        fi
        if [[ -r /dev/kvm && -w /dev/kvm ]]; then
            cc_check "KVM acceleration usable (emulator -accel-check)" "$emulator" -accel-check
        else
            cc_warn "/dev/kvm is not usable here: the emulator needs KVM"
        fi
    fi
    if [[ -n "${DISPLAY:-}" ]]; then
        renderer=$(glxinfo -B 2>/dev/null | sed -n 's/^OpenGL renderer string: //p')
        if [[ -z "$renderer" ]]; then
            cc_bad "OpenGL" "glxinfo cannot create a context on DISPLAY=$DISPLAY"
        elif [[ "$renderer" == *llvmpipe* ]]; then
            cc_warn "OpenGL renders on the CPU ($renderer): the emulator will be slow"
        else
            cc_ok "OpenGL on the GPU: $renderer"
        fi
    else
        cc_warn "no DISPLAY: the emulator's -gpu host needs an X display (Xwayland)"
    fi
    cc_section "Android Studio"
    studio="$HOME/.local/share/android-studio"
    if [[ -f "$studio/.cc-version" ]]; then
        cc_ok "Android Studio $(cat "$studio/.cc-version") in $studio"
        if [[ -L "$HOME/.local/bin/android-studio" ]]; then
            cc_warn "android-studio is the old symlink, without the emulator crash fix: run android-dev-support-bootstrap"
        elif [[ -x "$HOME/.local/bin/android-studio" ]]; then
            cc_ok "launcher: android-studio"
        else
            cc_warn "no android-studio launcher in ~/.local/bin: run android-dev-support-bootstrap"
        fi
    else
        cc_warn "Android Studio is not installed (android-dev-support-bootstrap, unless --no-studio)"
    fi
}

cc_smoke_main "$@"
