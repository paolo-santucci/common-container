# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/android-sdk/smoke.sh — checks for the Android SDK that
# stacks/android-sdk/bootstrap.sh installs into the user's home. A missing
# SDK is a warning for the image alone and a failure from --project on.
#
# Option it adds to the smoke test, in every project that sources this file:
#   --skip-android   for a container without the SDK (bootstrapped with
#                    --skip-android-sdk, for instance because its licences
#                    were not accepted): do not check the SDK nor the
#                    headless emulator (stacks/android-emulator/smoke.sh)
#
# The option sets CC_SKIP_ANDROID=1. A project guards with it its own checks
# that need the SDK (an APK build, NDK_HOME), and reports them with cc_skip:
#   if ((CC_SKIP_ANDROID)); then
#       cc_skip "debug APK (--skip-android)"
#   else
#       cc_check "debug APK" ./gradlew :app:assembleDebug
#   fi
# What the image itself ships for Android (a JDK, Rust targets) stays checked.
#
# Uses CC_ANDROID_PACKAGES (the same list the bootstrap installs) and
# ANDROID_HOME. Sourced after lib/smoke.sh; call cc_android_sdk_smoke.

CC_SKIP_ANDROID=0

cc_android_sdk_smoke_options() {
    case "$1" in
        --skip-android) CC_SKIP_ANDROID=1; CC_SHIFT=1 ;;
    esac
}

cc_android_sdk_smoke_usage() {
    cat <<'USAGE'
  --skip-android
               do not check what needs the Android SDK (for a container
               bootstrapped with --skip-android-sdk)
USAGE
}

CC_SMOKE_OPTION_HANDLERS+=(cc_android_sdk_smoke_options)
CC_SMOKE_USAGE_HANDLERS+=(cc_android_sdk_smoke_usage)

cc_android_sdk_smoke() {
    local sdk sdkmanager installed pkg bt
    sdk="${ANDROID_HOME:-$HOME/Android/Sdk}"
    sdkmanager="$sdk/cmdline-tools/latest/bin/sdkmanager"
    cc_section "Android SDK"
    if ((CC_SKIP_ANDROID)); then
        cc_skip "Android SDK (--skip-android)"
        return 0
    fi
    if [[ ! -x "$sdkmanager" ]]; then
        cc_missing "Android SDK" "the Android SDK is not installed in $sdk yet: run '$CC_PROJECT-bootstrap'"
        return 0
    fi
    cc_ok "Android command-line tools installed in $sdk"
    if [[ -f "$sdk/licenses/android-sdk-license" ]]; then
        cc_ok "Android SDK licence accepted"
    else
        cc_bad "SDK licences" "no accepted Android SDK licence: run '$CC_PROJECT-bootstrap' in a terminal"
    fi
    installed=$("$sdkmanager" --list_installed 2>/dev/null \
        | awk -F'|' 'NF > 1 { gsub(/[[:space:]]/, "", $1); print $1 }')
    for pkg in "${CC_ANDROID_PACKAGES[@]}"; do
        if grep -qxF -- "$pkg" <<<"$installed"; then
            cc_ok "SDK package installed: $pkg"
        else
            cc_missing "SDK $pkg" "SDK package missing: $pkg (run '$CC_PROJECT-bootstrap')"
        fi
    done
    [[ -x "$sdk/platform-tools/adb" ]] && cc_check "adb runs" "$sdk/platform-tools/adb" version
    for pkg in "${CC_ANDROID_PACKAGES[@]}"; do
        [[ "$pkg" == build-tools\;* ]] || continue
        bt="$sdk/build-tools/${pkg#build-tools;}"
        [[ -x "$bt/aapt2" ]] && cc_check "aapt2 runs (${pkg})" "$bt/aapt2" version
    done
}
