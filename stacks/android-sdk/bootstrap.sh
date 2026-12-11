# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/android-sdk/bootstrap.sh — install the Android SDK into the user's
# home. Its licence forbids redistribution, so no image carries it: the
# bootstrap downloads it after the user accepts the licences.
#
# Configuration (set before calling cc_android_sdk_step):
#   CC_ANDROID_PACKAGES   sdkmanager packages to install (array, required),
#                         e.g. ("platform-tools" "platforms;android-36"
#                         "build-tools;36.0.0")
#   ANDROID_HOME          where the SDK goes (default ~/Android/Sdk, the
#                         Android Studio default; the profile usually sets it)
#   ANDROID_CMDLINE_TOOLS_VERSION / ANDROID_CMDLINE_TOOLS_SHA256
#                         command-line tools build (default below) and an
#                         optional checksum of its zip
#
# Options it adds to the bootstrap:
#   --accept-android-licenses   accept without showing them (only once read)
#   --skip-android-sdk          do not install or update the SDK
#
# Sourced after lib/bootstrap.sh.

CC_ANDROID_ACCEPT=0
CC_ANDROID_SKIP=0
ANDROID_CMDLINE_TOOLS_VERSION="${ANDROID_CMDLINE_TOOLS_VERSION:-15859902}"
ANDROID_CMDLINE_TOOLS_SHA256="${ANDROID_CMDLINE_TOOLS_SHA256:-}"
CC_ANDROID_LICENCE_URL="https://developer.android.com/studio/terms"

cc_android_sdk_options() {
    case "$1" in
        --accept-android-licenses) CC_ANDROID_ACCEPT=1; CC_SHIFT=1 ;;
        --skip-android-sdk)        CC_ANDROID_SKIP=1;   CC_SHIFT=1 ;;
    esac
}

cc_android_sdk_usage() {
    cat <<'USAGE'
  --accept-android-licenses
                       accept the Android SDK licences without showing them.
                       Use it only if you have read and agree to them:
                       https://developer.android.com/studio/terms
  --skip-android-sdk   do not install or update the Android SDK
USAGE
}

CC_OPTION_HANDLERS+=(cc_android_sdk_options)
CC_USAGE_HANDLERS+=(cc_android_sdk_usage)

# cc_android_sdkmanager: path of sdkmanager in ANDROID_HOME.
cc_android_sdkmanager() { printf '%s' "${ANDROID_HOME:?}/cmdline-tools/latest/bin/sdkmanager"; }

cc_android_licences_accepted() { [[ -f "${ANDROID_HOME:?}/licenses/android-sdk-license" ]]; }

cc_android_install_cmdline_tools() {
    local tmp url rc
    url="https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS_VERSION}_latest.zip"
    tmp=$(mktemp -d) || return 1
    cc_info "downloading the command-line tools (build $ANDROID_CMDLINE_TOOLS_VERSION)"
    if ! curl -fsSL --retry 3 -o "$tmp/tools.zip" "$url"; then
        rm -rf "$tmp"; return 1
    fi
    if [[ -n "$ANDROID_CMDLINE_TOOLS_SHA256" ]] \
        && ! sha256sum -c - <<<"$ANDROID_CMDLINE_TOOLS_SHA256  $tmp/tools.zip" >/dev/null; then
        cc_error "checksum mismatch for $url"
        rm -rf "$tmp"; return 1
    fi
    unzip -q "$tmp/tools.zip" -d "$tmp" \
        && mkdir -p "$ANDROID_HOME/cmdline-tools" \
        && rm -rf "$ANDROID_HOME/cmdline-tools/latest" \
        && mv "$tmp/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
    rc=$?
    rm -rf "$tmp"
    return "$rc"
}

# cc_android_accept_licences: the licence step on its own (also used by
# images that need the acceptance for something else, such as Android
# Studio, which ships under the same agreement). Returns 0 when accepted.
cc_android_accept_licences() {
    local sdkmanager
    sdkmanager=$(cc_android_sdkmanager)
    if cc_android_licences_accepted; then
        cc_info "licences already accepted"
    elif ((CC_ANDROID_ACCEPT)); then
        yes 2>/dev/null | "$sdkmanager" --licenses >/dev/null 2>&1 || true
        cc_info "licences accepted (--accept-android-licenses)"
    elif cc_interactive; then
        cc_info "read each licence and answer y to accept it"
        "$sdkmanager" --licenses </dev/tty || true
    fi
    if cc_android_licences_accepted; then
        return 0
    fi
    cc_todo "accept the Android SDK licences: run '$CC_PROJECT-bootstrap' in a terminal, or add --accept-android-licenses once you have read them ($CC_ANDROID_LICENCE_URL)"
    return 1
}

# cc_android_sdk_step: command-line tools, licences, then the packages in
# CC_ANDROID_PACKAGES that are missing.
cc_android_sdk_step() {
    local sdkmanager installed pkg missing=()
    ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
    export ANDROID_HOME ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
    cc_step "Android SDK ($ANDROID_HOME)"
    if ((CC_ANDROID_SKIP)); then
        cc_info "skipped (--skip-android-sdk)"
        return 0
    fi
    if ! mkdir -p "$ANDROID_HOME" 2>/dev/null || [[ ! -w "$ANDROID_HOME" ]]; then
        cc_error "$ANDROID_HOME is not writable by $(id -un)"
        return 1
    fi
    sdkmanager=$(cc_android_sdkmanager)
    if [[ -x "$sdkmanager" ]]; then
        cc_info "command-line tools present"
    elif ! cc_android_install_cmdline_tools; then
        cc_error "could not install the Android command-line tools (network?)"
        return 1
    fi
    cc_android_accept_licences || return 0
    installed=$("$sdkmanager" --list_installed 2>/dev/null \
        | awk -F'|' 'NF > 1 { gsub(/[[:space:]]/, "", $1); print $1 }')
    for pkg in "${CC_ANDROID_PACKAGES[@]}"; do
        grep -qxF -- "$pkg" <<<"$installed" || missing+=("$pkg")
    done
    if [[ ${#missing[@]} -eq 0 ]]; then
        cc_info "packages up to date: ${CC_ANDROID_PACKAGES[*]}"
    else
        cc_info "installing: ${missing[*]}"
        if "$sdkmanager" --install "${missing[@]}" </dev/null >/dev/null; then
            cc_info "installed"
        else
            cc_error "sdkmanager could not install ${missing[*]} (network? a licence not accepted yet?)"
        fi
    fi
}
