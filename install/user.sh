#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# install/user.sh [--dir DIR]... [--safe-dir DIR]... — the development user
# every image runs as: `dev`, uid/gid 1000 (what `podman --userns=keep-id`
# and airtight-box map the host user onto), WITHOUT sudo. Root work goes
# through `podman exec --user root` or `airtight-box --root-run`.
#
#   --dir DIR       create DIR owned by dev (toolchains in /opt, seeds,
#                   /workspace), so the layers that fill it are written by dev
#                   instead of being chowned (a chown copies every file)
#   --safe-dir DIR  mark DIR safe for git system-wide (a toolchain that runs
#                   git in its own checkout, such as Flutter, keeps working
#                   when the container runs with another uid)
#
# Ubuntu images ship a user `ubuntu` on uid 1000; it is removed first.
# Override the defaults with CC_USER, CC_UID, CC_GID.
set -euo pipefail

user="${CC_USER:-dev}"
uid="${CC_UID:-1000}"
gid="${CC_GID:-1000}"
dirs=(/workspace)
safe_dirs=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dir)      dirs+=("$2"); shift ;;
        --safe-dir) safe_dirs+=("$2"); shift ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

if id -u ubuntu >/dev/null 2>&1; then userdel --remove ubuntu; fi
getent group "$gid" >/dev/null && groupdel "$(getent group "$gid" | cut -d: -f1)"
groupadd --gid "$gid" "$user"
useradd --uid "$uid" --gid "$gid" --create-home --shell /bin/bash "$user"
install -d -o "$uid" -g "$gid" -m 0755 "${dirs[@]}"
for dir in "${safe_dirs[@]}"; do
    git config --system --add safe.directory "$dir"
done
# No sudo, on purpose: fail the build if a base image granted it.
if [[ -e /etc/sudoers.d ]] && grep -rqs "^$user\b" /etc/sudoers /etc/sudoers.d; then
    echo "$user must not have sudo" >&2
    exit 1
fi
