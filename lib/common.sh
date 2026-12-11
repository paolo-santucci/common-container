# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# lib/common.sh — helpers shared by the bootstrap and smoke-test frameworks
# and by the stack modules. Sourced, never executed.
#
# In an image the library lives in /usr/local/lib/common-container (see
# install/library.sh); CC_ROOT points there. When a script runs from a
# checkout of common-container (tests), CC_ROOT is derived from this file.

[[ -n "${CC_COMMON_LOADED:-}" ]] && return 0
CC_COMMON_LOADED=1

CC_ROOT="${CC_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# cc_in_container: true inside Podman, Docker or distrobox.
cc_in_container() {
    [[ -f /run/.containerenv || -f /.dockerenv || -n "${container:-}" ]]
}

# cc_load_profile NAME: source /etc/profile.d/10-NAME.sh, or the profile.sh
# next to the calling script when the image is not installed (tests). The
# image sets most variables with ENV, but `su -`, SSH and some terminal
# integrations drop them; the profile restores them.
cc_load_profile() {
    local name="$1" caller_dir profile
    profile="/etc/profile.d/10-$name.sh"
    if [[ ! -r "$profile" ]]; then
        caller_dir="$(dirname "$(readlink -f "${BASH_SOURCE[-1]}")")"
        profile="$caller_dir/profile.sh"
    fi
    # shellcheck source=/dev/null
    [[ -r "$profile" ]] && . "$profile"
    return 0
}

# cc_seed_copy SEED TARGET: copy what TARGET lacks from SEED, never
# overwriting. Seeds are caches baked into the image (pub, crates, Gradle
# distributions) that bootstrap copies into the user's persistent home.
# Returns 0 when something was copied, 1 when TARGET already had everything,
# 2 on error.
cc_seed_copy() {
    local seed="$1" target="$2" before after
    [[ -d "$seed" ]] || return 2
    mkdir -p "$target" || return 2
    before=$(find "$target" -mindepth 1 -maxdepth 3 2>/dev/null | wc -l)
    cp -a --update=none "$seed/." "$target/" || return 2
    after=$(find "$target" -mindepth 1 -maxdepth 3 2>/dev/null | wc -l)
    [[ "$after" -gt "$before" ]]
}

# cc_first_line_with_version TOOL [FLAG]: the first output line of TOOL FLAG
# that carries a version number (for reports). Output is captured first:
# grep -m 1 on a pipe could SIGPIPE the tool under pipefail.
cc_tool_version() {
    local tool="$1" flag="${2:---version}" out line
    out=$("$tool" "$flag" 2>&1)
    line=$(grep -m 1 -E '[0-9]+\.[0-9]+|[0-9a-f]{12}' <<<"$out")
    echo "${line:-(no version output)}"
}

# The developer tools every container must have (RULES.md, "Required
# packages"). Command names, not package names.
CC_REQUIRED_TOOLS=(git gh git-filter-repo vim rg just)
