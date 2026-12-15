#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2317,SC2329 # hooks are called by the framework
#
# images/android-dev-support/bootstrap.sh — installed as
# `android-dev-support-bootstrap`. Downloads into the box's home what the
# image must not carry, after the user accepts the Android SDK licence (the
# same agreement covers Android Studio):
#
#   1. the Android SDK: command-line tools, platform-tools, the emulator and
#      the system images (stacks/android-sdk)
#   2. one AVD per system image
#   3. Android Studio, with a launcher exported to the host's application
#      menu
#   4. a report on KVM, the GPU the emulator will use and the display
#   5. android-dev-support-smoke-test
#
# Idempotent: every step checks before it changes anything. Never as root.

CC_PROJECT=android-dev-support
CC_REPO_URL=""
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

# shellcheck source=lib/bootstrap.sh
. "$CC_ROOT/lib/bootstrap.sh"
# shellcheck source=stacks/android-sdk/bootstrap.sh
. "$CC_ROOT/stacks/android-sdk/bootstrap.sh"

# Android Studio pin: https://developer.android.com/studio (Linux tarball).
STUDIO_VERSION="${STUDIO_VERSION:-2026.2.3.6}"
STUDIO_NAME="${STUDIO_NAME:-Android Studio Rabbit 3 | 2026.2.3}"
STUDIO_URL="${STUDIO_URL:-https://edgedl.me.gvt1.com/android/studio/ide-zips/2026.2.3.6/android-studio-rabbit3-linux.tar.gz}"
STUDIO_SHA256="${STUDIO_SHA256:-bf835cefceb7caaa38666d89b67b6b2502cd75e33f0d7e1c39a33b5f349f0889}"
STUDIO_DIR="$HOME/.local/share/android-studio"

APIS=()
DEVICE="pixel_7"
WITH_IMAGES=1
WITH_AVD=1
WITH_STUDIO=1

usage() {
    cat <<'USAGE'
Usage: android-dev-support-bootstrap [options]

  --api LEVEL          system image and AVD for this API level (repeatable;
                       default 36). Image: system-images;android-LEVEL;google_apis;x86_64,
                       AVD: phone-apiLEVEL
  --device PROFILE     avdmanager device profile for new AVDs (default pixel_7)
  --no-system-images   install neither system images nor AVDs (CI)
  --no-avd             install the system images, create no AVD
  --no-studio          do not install Android Studio
  --non-interactive    never prompt; steps that need input are reported instead
  --interactive        prompt even when stdin does not look like a terminal
  --skip-smoke-test    do not run android-dev-support-smoke-test at the end
USAGE
    cc_android_sdk_usage
    echo "  -h, --help           show this help"
}

parse() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --api)              [[ $# -ge 2 ]] || { echo "--api needs a level" >&2; exit 2; }
                                APIS+=("$2"); shift ;;
            --api=*)            APIS+=("${1#*=}") ;;
            --device)           [[ $# -ge 2 ]] || { echo "--device needs a profile" >&2; exit 2; }
                                DEVICE="$2"; shift ;;
            --no-system-images) WITH_IMAGES=0; WITH_AVD=0 ;;
            --no-avd)           WITH_AVD=0 ;;
            --no-studio)        WITH_STUDIO=0 ;;
            --non-interactive)  CC_INTERACTIVE=0 ;;
            --interactive)      CC_INTERACTIVE=1 ;;
            --skip-smoke-test)  CC_SKIP_SMOKE=1 ;;
            -h|--help)          usage; exit 0 ;;
            *)
                CC_SHIFT=0
                cc_android_sdk_options "$@"
                [[ "$CC_SHIFT" -gt 0 ]] || { echo "Unknown option: $1" >&2; usage >&2; exit 2; }
                shift $((CC_SHIFT - 1)) ;;
        esac
        shift
    done
    [[ ${#APIS[@]} -gt 0 ]] || APIS=(36)
    if [[ "$CC_INTERACTIVE" == "auto" ]]; then
        if [[ -t 0 && -t 1 ]]; then CC_INTERACTIVE=1; else CC_INTERACTIVE=0; fi
    fi
}

system_image() { printf 'system-images;android-%s;google_apis;x86_64' "$1"; }

step_environment() {
    cc_step "Environment"
    if [[ -n "${CONTAINER_ID:-}" || -n "${DISTROBOX_ENTER_PATH:-}" ]]; then
        cc_info "inside the distrobox '${CONTAINER_ID:-?}' as $(id -un), HOME=$HOME"
    elif cc_in_container; then
        cc_info "inside a container that does not look like distrobox ($(id -un), HOME=$HOME)"
    else
        cc_info "not inside a container: this script is meant for the android-dev-support box"
    fi
    [[ "$(id -u)" -ne 0 ]] || cc_error "running as root: run the bootstrap as your user"
    if [[ -n "${DISTROBOX_HOST_HOME:-}" && "$HOME" == "$DISTROBOX_HOST_HOME" ]]; then
        cc_todo "the box shares your real home, so the SDK (several GB) lands there: recreate it with its own --home (docs/android-dev-support.md)"
    fi
}

step_avds() {
    local api image name avdmanager out
    cc_step "Virtual devices"
    if ((WITH_AVD == 0)); then
        cc_info "skipped"
        return 0
    fi
    avdmanager="$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager"
    if [[ ! -x "$avdmanager" ]] || ! cc_android_licences_accepted; then
        cc_info "skipped (the SDK is not installed yet)"
        return 0
    fi
    for api in "${APIS[@]}"; do
        image=$(system_image "$api")
        name="phone-api$api"
        if "$ANDROID_HOME/emulator/emulator" -list-avds 2>/dev/null | grep -qxF "$name"; then
            cc_info "$name exists"
        # avdmanager asks whether to create a custom hardware profile, and
        # prints a harmless "Could not load devices from .../devices.xml".
        elif out=$(echo no | "$avdmanager" create avd -n "$name" -k "$image" -d "$DEVICE" 2>&1) \
                && "$ANDROID_HOME/emulator/emulator" -list-avds 2>/dev/null | grep -qxF "$name"; then
            cc_info "created $name ($image on $DEVICE)"
        else
            cc_error "could not create $name:"
            cc_show_tail "$out" 8
        fi
    done
}

step_studio() {
    local tmp launcher wrapper icon desktop
    cc_step "Android Studio ($STUDIO_NAME)"
    if ((WITH_STUDIO == 0)); then
        cc_info "skipped (--no-studio)"
        return 0
    fi
    if [[ "$(cat "$STUDIO_DIR/.cc-version" 2>/dev/null)" == "$STUDIO_VERSION" ]]; then
        cc_info "installed in $STUDIO_DIR"
    elif ! cc_android_licences_accepted; then
        cc_info "waiting for the licence: Android Studio ships under the Android SDK licence"
        return 0
    else
        mkdir -p "$HOME/.cache"
        tmp=$(mktemp -d "$HOME/.cache/android-studio.XXXXXX") || return 1
        cc_info "downloading $(basename "$STUDIO_URL") (about 1.6 GB)"
        if ! curl -fL --retry 3 --progress-bar -o "$tmp/studio.tar.gz" "$STUDIO_URL"; then
            cc_error "download failed: $STUDIO_URL"
            rm -rf "$tmp"
            return 1
        fi
        if ! sha256sum -c - <<<"$STUDIO_SHA256  $tmp/studio.tar.gz" >/dev/null; then
            cc_error "checksum mismatch for $STUDIO_URL"
            rm -rf "$tmp"
            return 1
        fi
        tar -xzf "$tmp/studio.tar.gz" -C "$tmp" \
            && rm -rf "$STUDIO_DIR" \
            && mkdir -p "$(dirname "$STUDIO_DIR")" \
            && mv "$tmp/android-studio" "$STUDIO_DIR" \
            && printf '%s\n' "$STUDIO_VERSION" > "$STUDIO_DIR/.cc-version"
        rm -rf "$tmp"
        [[ -f "$STUDIO_DIR/.cc-version" ]] || { cc_error "could not unpack Android Studio"; return 1; }
        cc_info "installed in $STUDIO_DIR"
    fi
    launcher="$STUDIO_DIR/bin/studio"
    [[ -x "$launcher" ]] || launcher="$STUDIO_DIR/bin/studio.sh"
    icon="$STUDIO_DIR/bin/studio.svg"
    [[ -f "$icon" ]] || icon="$STUDIO_DIR/bin/studio.png"
    mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
    # A wrapper, not a symlink: the emulators Android Studio starts inherit
    # its environment, so they get the same glibc preload as android-emulator
    # (docs/android-dev-support.md, "The emulator crashes"). rm first: older
    # bootstraps left a symlink into Studio, which > would write through.
    wrapper="$HOME/.local/bin/android-studio"
    rm -f "$wrapper"
    cat > "$wrapper" <<WRAPPER
#!/usr/bin/env bash
# Written by android-dev-support-bootstrap: Android Studio with glibc's
# allocator preloaded for the emulators it starts
# (ANDROID_EMULATOR_KEEP_TCMALLOC=1: without).
libc="/lib/\$(uname -m)-linux-gnu/libc.so.6"
if [[ "\${ANDROID_EMULATOR_KEEP_TCMALLOC:-0}" != 1 && -e "\$libc" ]]; then
    case ":\${LD_PRELOAD:-}:" in
        *":\$libc:"*) ;;
        *) export LD_PRELOAD="\$libc\${LD_PRELOAD:+:\$LD_PRELOAD}" ;;
    esac
fi
exec "$launcher" "\$@"
WRAPPER
    chmod 0755 "$wrapper"
    desktop="$HOME/.local/share/applications/android-studio.desktop"
    cat > "$desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Android Studio
Comment=Android IDE (android-dev-support box)
Exec=$wrapper %f
Icon=$icon
Categories=Development;IDE;
StartupWMClass=jetbrains-studio
Terminal=false
DESKTOP
    if command -v distrobox-export >/dev/null 2>&1; then
        if distrobox-export --app android-studio >/dev/null 2>&1; then
            cc_info "launcher exported to the host's application menu"
        else
            cc_todo "export the launcher by hand: distrobox-export --app android-studio"
        fi
    else
        cc_info "start it with: android-studio"
    fi
}

step_host() {
    local renderer
    cc_step "Host"
    if [[ ! -e /dev/kvm ]]; then
        cc_todo "/dev/kvm is missing: enable virtualisation in the firmware (the emulator needs KVM)"
    elif [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
        cc_todo "/dev/kvm is not usable by $(id -un) ($(stat -c '%U:%G %a' /dev/kvm)): add yourself to the kvm group on the host"
    else
        cc_info "/dev/kvm usable"
    fi
    if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
        cc_info "no display in this shell: start the emulator from a graphical session"
    elif renderer=$(glxinfo -B 2>/dev/null | sed -n 's/^OpenGL renderer string: //p') && [[ -n "$renderer" ]]; then
        if [[ "$renderer" == *llvmpipe* ]]; then
            cc_todo "OpenGL renders on the CPU ($renderer): check the GPU drivers in the box"
        else
            cc_info "OpenGL renderer: $renderer (android-emulator uses -gpu host)"
        fi
    fi
    if command -v nvidia-smi >/dev/null 2>&1; then
        cc_info "NVIDIA GPU available: 'android-emulator --nvidia' renders on it"
    fi
}

main() {
    local api
    set -uo pipefail
    parse "$@"
    cc_load_profile "$CC_PROJECT"
    step_environment
    CC_ANDROID_PACKAGES=("platform-tools" "emulator")
    if ((WITH_IMAGES)); then
        for api in "${APIS[@]}"; do CC_ANDROID_PACKAGES+=("$(system_image "$api")"); done
    fi
    cc_android_sdk_step
    step_avds
    step_studio
    step_host
    if ((CC_SKIP_SMOKE == 0)); then
        cc_step "Smoke test"
        android-dev-support-smoke-test || CC_SMOKE_RC=$?
    fi
    cc_step_summary
}

main "$@"
