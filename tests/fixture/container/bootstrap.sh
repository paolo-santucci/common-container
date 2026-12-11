#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2317,SC2329 # hooks are called by the framework
#
# container/bootstrap.sh — installed as `ccdemo-bootstrap`. The fixture
# project of the common-container tests, and a working example of a
# project bootstrap built on lib/bootstrap.sh and a stack module.

CC_PROJECT=ccdemo
CC_REPO_URL=https://github.com/paolo-santucci/common-container.git
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

cc_is_checkout() { [[ -f "$1/.ccdemo" && -f "$1/Cargo.toml" ]]; }

# shellcheck source=lib/bootstrap.sh
. "$CC_ROOT/lib/bootstrap.sh"
# shellcheck source=stacks/rust/bootstrap.sh
. "$CC_ROOT/stacks/rust/bootstrap.sh"

# The Fedora fixture has no Rust toolchain: the Rust steps then only report.
cc_project_steps() {
    if command -v cargo >/dev/null 2>&1; then
        cc_rust_toolchain_step
        # shellcheck disable=SC2119 # no extra arguments
        cc_cargo_seed_step
    else
        cc_step "Rust"
        cc_info "no Rust toolchain in this image"
    fi
}

cc_bootstrap_main "$@"
