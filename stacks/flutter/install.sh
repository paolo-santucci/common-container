#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/flutter/install.sh — install a pinned Flutter SDK into
# FLUTTER_ROOT (default /opt/flutter, which must exist and belong to the
# user running this: create it with install/user.sh --dir /opt/flutter
# --safe-dir /opt/flutter). Run as the development user in a Containerfile.
#
#   install.sh --archive VERSION SHA256   the official stable tarball,
#                                         checksum-verified
#   install.sh --git TAG COMMIT           a clone of the tag, refused unless it
#                                         resolves to COMMIT
#
# Environment:
#   FLUTTER_CONFIG_FLAGS   extra `flutter config` flags, e.g.
#                          "--no-enable-web --enable-linux-desktop"
#   FLUTTER_PRECACHE_FLAGS `flutter precache` flags, e.g.
#                          "--android --no-ios --no-web"
#
# Analytics are always switched off. The pin is recorded in
# $FLUTTER_ROOT/.cc-flutter for stacks/flutter/smoke.sh.
set -euo pipefail

root="${FLUTTER_ROOT:-/opt/flutter}"
mode="${1:-}"
case "$mode" in
    --archive)
        version="$2"; sha256="$3"
        curl -fsSL --retry 3 -o /tmp/flutter.tar.xz \
            "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${version}-stable.tar.xz"
        echo "${sha256}  /tmp/flutter.tar.xz" | sha256sum -c -
        tar -xJf /tmp/flutter.tar.xz -C "$root" --strip-components=1
        rm /tmp/flutter.tar.xz
        commit=$(git -C "$root" rev-parse HEAD 2>/dev/null || echo unknown) ;;
    --git)
        version="$2"; commit="$3"
        git clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$root"
        test "$(git -C "$root" rev-parse HEAD)" = "$commit" ;;
    *)
        echo "usage: $0 --archive VERSION SHA256 | --git TAG COMMIT" >&2
        exit 2 ;;
esac

export PATH="$root/bin:$root/bin/cache/dart-sdk/bin:$PATH"
flutter config --no-analytics --no-cli-animations
dart --disable-analytics
# shellcheck disable=SC2086 # the flags are a list on purpose
[[ -z "${FLUTTER_CONFIG_FLAGS:-}" ]] || flutter config ${FLUTTER_CONFIG_FLAGS}
# shellcheck disable=SC2086
flutter precache ${FLUTTER_PRECACHE_FLAGS:-}
flutter --version
printf 'VERSION=%s\nCOMMIT=%s\n' "$version" "$commit" > "$root/.cc-flutter"
