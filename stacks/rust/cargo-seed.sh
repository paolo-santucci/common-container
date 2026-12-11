#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/rust/cargo-seed.sh DIR [--locked] [--target T]... — fill the crate
# seed (/opt/cargo-seed, created for the development user) with what the
# manifest in DIR needs. DIR holds the project's Cargo.toml (and Cargo.lock)
# with empty stub targets, never the sources. Run as the development user.
set -euo pipefail
dir="$1"
shift
cd "$dir"
CARGO_HOME=/opt/cargo-seed cargo fetch "$@"
rm -rf /opt/cargo-seed/.package-cache /opt/cargo-seed/.global-cache
