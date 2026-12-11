#!/usr/bin/env bash
# SPDX-License-Identifier: @SPDX@
# shellcheck disable=SC2317,SC2329 # hooks are called by the framework
#
# container/smoke-test.sh — installed as `@PROJECT@-smoke-test`. The common
# checks (user, environment, required tools exercised, host integration,
# the checkout) come from container/common/lib/smoke.sh; this file adds the
# project's (RULES.md, section 9).

CC_PROJECT=@PROJECT@
CC_ENV_VARS=(RUSTUP_HOME)                 # what the image sets with ENV
CC_EXTRA_TOOLS=(cargo rustc shellcheck)   # more commands to find and report
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

cc_is_checkout() { [[ -f "$1/TODO-marker-file" ]]; }

# shellcheck source=lib/smoke.sh
. "$CC_ROOT/lib/smoke.sh"
# shellcheck source=stacks/rust/smoke.sh
. "$CC_ROOT/stacks/rust/smoke.sh"

# Image level: toolchains at their pins, able to build something offline.
cc_smoke_image() {
    cc_rust_smoke rustfmt clippy
}

# --project and --full, run inside the checkout.
cc_smoke_project() {
    cc_rust_project_smoke --locked
    cc_check "cargo test" cargo test --locked
    if cc_level_at_least full; then
        cc_section "Full verification (what CI runs)"
        cc_check "cargo fmt --check" cargo fmt --all -- --check
        cc_check "cargo clippy -D warnings" cargo clippy --locked --all-targets -- -D warnings
    fi
}

cc_smoke_main "$@"
