#!/usr/bin/env bash
# SPDX-License-Identifier: @SPDX@
# shellcheck disable=SC2317,SC2329 # hooks are called by the framework
#
# container/bootstrap.sh — installed as `@PROJECT@-bootstrap`. Sets up what
# the image cannot carry (RULES.md, section 6). The common steps (git
# identity, GitHub CLI, checkout, safe.directory, smoke test, summary) come
# from container/common/lib/bootstrap.sh; this file adds the project's.

CC_PROJECT=@PROJECT@
CC_REPO_URL=https://github.com/paolo-santucci/@PROJECT@.git
CC_REPO_BRANCH=""          # the development branch, if it is not the default
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"

# True when $1 is a checkout of the project. TODO: test files only this
# repository has.
cc_is_checkout() { [[ -f "$1/TODO-marker-file" ]]; }

# shellcheck source=lib/bootstrap.sh
. "$CC_ROOT/lib/bootstrap.sh"
# Stack modules the project uses (example: Rust).
# shellcheck source=stacks/rust/bootstrap.sh
. "$CC_ROOT/stacks/rust/bootstrap.sh"

# The project's steps, after the common ones. CC_REPO_DIR is the checkout
# (empty when none was found).
cc_project_steps() {
    cc_rust_toolchain_step
    cc_cargo_seed_step --locked
}

cc_bootstrap_main "$@"
