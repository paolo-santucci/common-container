#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2317,SC2329 # hooks are called by the framework
#
# container/smoke-test.sh — installed as `ccdemo-smoke-test`. The fixture
# project of the common-container tests, and a working example of a project
# smoke test built on lib/smoke.sh and a stack module.

CC_PROJECT=ccdemo
CC_ENV_VARS=()
CC_EXTRA_TOOLS=(shellcheck jq)
# The Fedora fixture image has no Rust toolchain.
if command -v cargo >/dev/null 2>&1; then
    CC_ENV_VARS+=(RUSTUP_HOME)
    CC_EXTRA_TOOLS+=(cargo rustc)
fi
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

cc_is_checkout() { [[ -f "$1/.ccdemo" && -f "$1/Cargo.toml" ]]; }

# shellcheck source=lib/smoke.sh
. "$CC_ROOT/lib/smoke.sh"
# shellcheck source=stacks/rust/smoke.sh
. "$CC_ROOT/stacks/rust/smoke.sh"

cc_smoke_image() {
    if command -v cargo >/dev/null 2>&1; then
        cc_rust_smoke rustfmt
    else
        cc_section "Rust"
        cc_warn "no Rust toolchain in this image (the Fedora fixture has none)"
    fi
}

cc_smoke_project() {
    command -v cargo >/dev/null 2>&1 || return 0
    # shellcheck disable=SC2119 # no extra arguments
    cc_rust_project_smoke
    cc_check "cargo build" cargo build --quiet --offline
    if cc_level_at_least full; then
        cc_section "Full verification"
        ccdemo_runs() { [[ "$(just run)" == "ccdemo 42" ]]; }
        cc_check "just run prints the expected line" ccdemo_runs
        cc_check "cargo fmt --check" cargo fmt --check
    fi
}

cc_smoke_main "$@"
