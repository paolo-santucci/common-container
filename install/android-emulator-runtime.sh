#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# install/android-emulator-runtime.sh — the system libraries the headless
# Android emulator (stacks/android-emulator) loads. The emulator itself and
# its system image are not redistributable: the bootstrap downloads them
# into the user's home after the licences are accepted. Run as root in a
# Containerfile, after install/base-ubuntu.sh:
#
#   RUN /usr/local/lib/common-container/install/android-emulator-runtime.sh
#
# Ubuntu only for now: no project on another distribution runs the
# emulator. The windowed emulator, with its Qt front end and the GPU, runs
# in the android-dev-support distrobox instead (docs/android-dev-support.md).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

if ! command -v apt-get >/dev/null 2>&1; then
    echo "android-emulator-runtime.sh supports Ubuntu images only" >&2
    exit 1
fi

# What the emulator launcher and its headless QEMU link against, beyond
# the libraries it bundles in emulator/lib64. The smoke test checks with
# ldd that nothing is missing.
packages=(
    libasound2t64 libdbus-1-3 libdrm2 libegl1 libfontconfig1 libgbm1 libgl1
    libnss3 libpulse0 libx11-6 libx11-xcb1 libxcb1 libxcomposite1 libxcursor1
    libxdamage1 libxext6 libxfixes3 libxi6 libxkbcommon0 libxkbfile1 libxrandr2
    libxtst6 zlib1g
)

apt-get update
apt-get install -y --no-install-recommends "${packages[@]}"
rm -rf /var/lib/apt/lists/*
