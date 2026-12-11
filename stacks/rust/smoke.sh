# shellcheck shell=bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2034,SC2317,SC2329
#
# stacks/rust/smoke.sh — checks for a toolchain installed by
# stacks/rust/install.sh.
#
#   cc_rust_smoke [COMPONENT...] [--target T]...   rustc is the recorded
#                     toolchain, the components and targets are installed,
#                     cargo builds and runs a crate offline, the crate seed
#   cc_rust_project_smoke [ARG...]   at --project: the checkout's pinned
#                     toolchain is installed and `cargo fetch --offline ARG...`
#                     succeeds (the cache covers the checkout)
#
# Sourced after lib/smoke.sh.

cc_cargo_works() {
    local d="$CC_WORK/hello"
    mkdir -p "$d/src" \
        && printf '[package]\nname = "hello"\nversion = "0.1.0"\nedition = "2021"\n' > "$d/Cargo.toml" \
        && printf 'fn main() { println!("{}", (1..=3).sum::<u32>()); }\n' > "$d/src/main.rs" \
        && [[ "$(cd "$d" && cargo run --quiet --offline 2>&1)" == "6" ]]
}

cc_rust_smoke() {
    local image rv components=() targets=() item installed
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --target) targets+=("$2"); shift ;;
            *)        components+=("$1") ;;
        esac
        shift
    done
    cc_section "Rust"
    image=$(cat "${RUSTUP_HOME:-/opt/rustup}/cc-toolchain" 2>/dev/null || true)
    rv=$(rustc --version 2>/dev/null | awk '{print $2}')
    if [[ -z "$rv" ]]; then
        cc_bad "rustc" "rustc does not run (RUSTUP_HOME=${RUSTUP_HOME:-<unset>})"
    elif [[ -z "$image" || "$image" == stable || "$rv" == "$image" ]]; then
        cc_ok "rustc $rv${image:+ (image toolchain: $image)}"
    else
        cc_warn "rustc is $rv, the image was built for $image (a rust-toolchain.toml override?)"
    fi
    if [[ ${#components[@]} -gt 0 ]]; then
        installed=$(rustup component list --installed 2>/dev/null)
        for item in "${components[@]}"; do
            if grep -q "^$item" <<<"$installed"; then
                cc_ok "component installed: $item"
            else
                cc_bad "component $item" "the toolchain lacks $item"
            fi
        done
    fi
    if [[ ${#targets[@]} -gt 0 ]]; then
        installed=$(rustup target list --installed 2>/dev/null)
        for item in "${targets[@]}"; do
            if grep -qx "$item" <<<"$installed"; then
                cc_ok "target installed: $item"
            else
                cc_bad "target $item" "the toolchain lacks the $item target"
            fi
        done
    fi
    cc_check "cargo builds and runs a crate (offline)" cc_cargo_works
    cc_seed_smoke "crate cache" /opt/cargo-seed "${CARGO_HOME:-$HOME/.cargo}"
}

cc_rust_project_smoke() {
    local want
    if [[ -f rust-toolchain.toml ]]; then
        want=$(sed -n 's/^[[:space:]]*channel[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' rust-toolchain.toml | head -n 1)
        if rustup toolchain list 2>/dev/null | grep -q "^$want-"; then
            cc_ok "Rust $want (rust-toolchain.toml) is installed"
        else
            cc_bad "Rust toolchain" "the checkout pins Rust $want, which is not installed: run '$CC_PROJECT-bootstrap' or pull a newer image"
        fi
    fi
    if cargo fetch --offline "$@" >/dev/null 2>&1; then
        cc_ok "every crate the checkout needs is cached (offline builds work)"
    else
        cc_check "cargo fetch (network)" cargo fetch --quiet "$@"
    fi
}
