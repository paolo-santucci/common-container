# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/flutter/bootstrap.sh — per-user Flutter set-up. Flutter keeps its
# settings in the user's home, so the image's own settings do not carry
# over to a persistent home: they are applied again here.
#
#   cc_flutter_settings_step [FLAG...]   analytics off plus FLAG..., e.g.
#                                        --no-enable-web --enable-linux-desktop
#   cc_pub_seed_step                     copy /opt/pub-cache-seed into the
#                                        user's pub cache
#
# Sourced after lib/bootstrap.sh.

cc_flutter_settings_step() {
    cc_step "Flutter settings"
    if ! command -v flutter >/dev/null 2>&1; then
        cc_error "flutter is not on PATH"
        return 1
    fi
    if flutter config --no-analytics --no-cli-animations "$@" >/dev/null 2>&1 \
        && dart --disable-analytics >/dev/null 2>&1; then
        cc_info "analytics off${*:+; $*}"
    else
        cc_error "flutter config failed (is $HOME writable?)"
    fi
}

cc_pub_seed_step() {
    cc_step "Pub cache"
    cc_seed_step "pub cache" /opt/pub-cache-seed "${PUB_CACHE:-$HOME/.pub-cache}"
}
