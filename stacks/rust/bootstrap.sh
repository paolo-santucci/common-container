# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/rust/bootstrap.sh — per-user Rust set-up.
#
#   cc_rust_toolchain_step          install the channel the checkout's
#                                   rust-toolchain.toml pins, if the image
#                                   lacks it (it then lives in this container
#                                   only: pulling a newer image keeps it)
#   cc_cargo_seed_step [ARG...]     copy /opt/cargo-seed into ~/.cargo, then
#                                   `cargo fetch ARG...` in the checkout for
#                                   what the image does not have, offline
#                                   first (e.g. --locked --target T)
#
# Sourced after lib/bootstrap.sh; uses CC_REPO_DIR.

cc_rust_toolchain_step() {
    local want image
    cc_step "Rust toolchain"
    image=$(cat "${RUSTUP_HOME:-/opt/rustup}/cc-toolchain" 2>/dev/null || echo "?")
    if [[ -z "$CC_REPO_DIR" || ! -f "$CC_REPO_DIR/rust-toolchain.toml" ]]; then
        cc_info "the image has Rust $image"
        return 0
    fi
    want=$(sed -n 's/^[[:space:]]*channel[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$CC_REPO_DIR/rust-toolchain.toml" | head -n 1)
    if rustup toolchain list 2>/dev/null | grep -q "^$want-"; then
        cc_info "Rust $want installed (rust-toolchain.toml)"
    elif CARGO_HOME=/opt/cargo rustup toolchain install "$want" --profile minimal \
            --component rustfmt --component clippy >/dev/null 2>&1; then
        cc_info "installed Rust $want, which the checkout pins (the image has $image);"
        cc_info "it lives in this container only: pull a newer image to keep it"
    else
        cc_error "could not install Rust $want (network?)"
    fi
}

cc_cargo_seed_step() {
    cc_step "Crate cache"
    cc_seed_step "crate cache" /opt/cargo-seed "${CARGO_HOME:-$HOME/.cargo}"
    if [[ -z "$CC_REPO_DIR" ]]; then
        cc_info "cargo fetch skipped (no checkout)"
    elif (cd "$CC_REPO_DIR" && cargo fetch --offline "$@" >/dev/null 2>&1); then
        cc_info "every crate the checkout needs is cached (offline builds work)"
    elif (cd "$CC_REPO_DIR" && cargo fetch --quiet "$@"); then
        cc_info "fetched the crates the checkout added since the image was built"
    else
        cc_error "cargo fetch failed (network? a Cargo.lock out of date?)"
    fi
}
