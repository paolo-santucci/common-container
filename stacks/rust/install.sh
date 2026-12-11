#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/rust/install.sh — rustup and a Rust toolchain in /opt, so they
# survive a persistent home: RUSTUP_HOME=/opt/rustup, the rustup proxies
# (cargo, rustc, rustfmt, clippy) in /opt/cargo/bin. At run time CARGO_HOME
# stays at its default, ~/.cargo: the crate cache and `cargo install` belong
# to the user. Create both directories for the development user first
# (install/user.sh --dir /opt/rustup --dir /opt/cargo) and run this as that
# user. The image sets ENV RUSTUP_HOME=/opt/rustup PATH=/opt/cargo/bin:$PATH.
#
#   install.sh [--toolchain-file FILE | --toolchain NAME]
#              [--component C]... [--target T]... [--cargo-install CRATE@VER]...
#
# --toolchain-file reads `channel` from a rust-toolchain.toml (default:
# --toolchain stable). The toolchain is recorded in
# /opt/rustup/cc-toolchain for stacks/rust/smoke.sh.
set -euo pipefail

toolchain=stable
components=()
targets=()
crates=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --toolchain-file) toolchain=$(sed -n 's/^[[:space:]]*channel[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$2" | head -n 1); shift ;;
        --toolchain)      toolchain="$2"; shift ;;
        --component)      components+=(--component "$2"); shift ;;
        --target)         targets+=("$2"); shift ;;
        --cargo-install)  crates+=("$2"); shift ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done
test -n "$toolchain"

export RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo
export PATH="/opt/cargo/bin:$PATH"
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 https://sh.rustup.rs -o /tmp/rustup-init.sh
sh /tmp/rustup-init.sh -y --no-modify-path --profile minimal --default-toolchain none
rm /tmp/rustup-init.sh
rustup toolchain install "$toolchain" --profile minimal "${components[@]}" --no-self-update
rustup default "$toolchain"
for target in "${targets[@]}"; do
    rustup target add "$target" --toolchain "$toolchain"
done
for crate in "${crates[@]}"; do
    cargo install --locked "${crate%@*}" --version "=${crate#*@}"
done
# What cargo install downloaded belongs to no user: drop it.
rm -rf /opt/cargo/registry /opt/cargo/git
rustc --version
printf '%s\n' "$toolchain" > /opt/rustup/cc-toolchain
