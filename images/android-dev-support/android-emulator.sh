#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# android-emulator [AVD] [--nvidia] [-- EMULATOR-ARGS...] — start an AVD
# with the GPU (-gpu host) and without usage statistics (-no-metrics).
# Without AVD: the only one installed, or a list to choose from.
#   --nvidia   render on the NVIDIA GPU (PRIME offload) instead of the
#              integrated one
set -euo pipefail
# shellcheck source=/dev/null
[[ -r /etc/profile.d/10-android-dev-support.sh ]] && . /etc/profile.d/10-android-dev-support.sh

emulator="$ANDROID_HOME/emulator/emulator"
[[ -x "$emulator" ]] || { echo "the emulator is not installed: run android-dev-support-bootstrap" >&2; exit 1; }

avd=""
extra=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --nvidia) export __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia ;;
        --)       shift; extra+=("$@"); break ;;
        -h|--help) sed -n '3,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)        avd="$1" ;;
    esac
    shift
done

if [[ -z "$avd" ]]; then
    mapfile -t avds < <("$emulator" -list-avds 2>/dev/null)
    case ${#avds[@]} in
        0) echo "no AVD: create one with android-dev-support-bootstrap (or Android Studio)" >&2; exit 1 ;;
        1) avd="${avds[0]}" ;;
        *) echo "several AVDs, choose one: ${avds[*]}" >&2; exit 2 ;;
    esac
fi
exec "$emulator" -avd "$avd" -gpu host -no-metrics "${extra[@]}"
