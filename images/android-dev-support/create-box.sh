#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# create-box.sh — run on the HOST: create the android-dev-support distrobox
# the way docs/android-dev-support.md describes, then run its bootstrap.
#
#   create-box.sh [--name NAME] [--image IMAGE] [--home DIR] [--no-nvidia]
#                 [--share-host-network] [-- BOOTSTRAP-OPTIONS...]
#
# Defaults:
#   name    android-dev-support
#   image   ghcr.io/paolo-santucci/android-dev-support:latest
#   home    ~/.local/share/distrobox-homes/<name>: the SDK, the AVDs and
#           Android Studio (several GB) stay out of your real home
#   NVIDIA  --nvidia when nvidia-smi works on the host
#   network the box gets its own network namespace (--unshare-netns): inside
#           the emulator 10.0.2.2 is the localhost of whoever runs it, so an
#           app under test would otherwise reach the services listening on
#           the host's 127.0.0.1. --share-host-network turns this off.
set -euo pipefail

name=android-dev-support
image=ghcr.io/paolo-santucci/android-dev-support:latest
home=""
nvidia=auto
netns=1
bootstrap_args=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --name)  name="$2"; shift ;;
        --image) image="$2"; shift ;;
        --home)  home="$2"; shift ;;
        --no-nvidia) nvidia=0 ;;
        --share-host-network) netns=0 ;;
        --) shift; bootstrap_args=("$@"); break ;;
        -h|--help) sed -n '3,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done
[[ -n "$home" ]] || home="$HOME/.local/share/distrobox-homes/$name"

command -v distrobox >/dev/null || { echo "distrobox is not installed on this host" >&2; exit 1; }
if [[ -f /run/.containerenv || -n "${CONTAINER_ID:-}" ]]; then
    echo "run this on the host, not inside a container" >&2
    exit 1
fi

args=(create --name "$name" --image "$image" --home "$home" --pull)
((netns)) && args+=(--unshare-netns)
if [[ "$nvidia" == auto ]] && nvidia-smi >/dev/null 2>&1; then
    args+=(--nvidia)
fi
mkdir -p "$home"
echo "+ distrobox ${args[*]}"
distrobox "${args[@]}"
echo "+ distrobox enter $name -- android-dev-support-bootstrap ${bootstrap_args[*]}"
distrobox enter "$name" -- android-dev-support-bootstrap "${bootstrap_args[@]}"
