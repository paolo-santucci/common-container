# shellcheck shell=bash
# SPDX-License-Identifier: AGPL-3.0-only
# The *_works helpers are called through cc_check; shellcheck cannot see that.
# shellcheck disable=SC2034,SC2317,SC2329
#
# lib/smoke.sh — the framework behind every `<project>-smoke-test`.
# Sourced by the project's container/smoke-test.sh; see
# templates/smoke-test.sh and RULES.md ("Smoke tests").
#
# The project script sets, before sourcing this file:
#   CC_PROJECT        project name (required)
#   CC_ENV_VARS       variables the image must set (optional array)
#   CC_EXTRA_TOOLS    commands to check besides the required ones (optional)
# and defines:
#   cc_is_checkout DIR    true when DIR is a checkout of the project (required)
#   cc_smoke_image        the project's image checks (optional)
#   cc_smoke_project      the project's checks for --project and --full; it
#                         runs inside the checkout, CC_LEVEL tells which
#                         (optional)
# Extra options: CC_SMOKE_OPTION_HANDLERS / CC_SMOKE_USAGE_HANDLERS, as in
# lib/bootstrap.sh.
#
# Then:  cc_smoke_main "$@"
#
# Levels, each one including the previous:
#   image     (default) the image and what the host passed in; no checkout,
#             no network
#   project   also the checkout: readable, writable, a real build
#   full      also what the project's CI runs
#
# Every check runs and reports; warnings never fail the run. Exit status 0
# when every check passed, 1 otherwise.

# shellcheck source=lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

CC_LEVEL="image"
CC_REPO_DIR=""
CC_PASS=0
CC_FAIL=0
CC_WARN=0
CC_FAILED_CHECKS=()
CC_SMOKE_OPTION_HANDLERS=()
CC_SMOKE_USAGE_HANDLERS=()
declare -p CC_ENV_VARS >/dev/null 2>&1 || CC_ENV_VARS=()
declare -p CC_EXTRA_TOOLS >/dev/null 2>&1 || CC_EXTRA_TOOLS=()

if [[ -t 1 ]]; then
    CC_C_OK=$'\e[32m'; CC_C_FAIL=$'\e[31m'; CC_C_WARN=$'\e[33m'; CC_C_HEAD=$'\e[1m'; CC_C_OFF=$'\e[0m'
else
    CC_C_OK=""; CC_C_FAIL=""; CC_C_WARN=""; CC_C_HEAD=""; CC_C_OFF=""
fi

cc_section() { printf '\n%s== %s ==%s\n' "$CC_C_HEAD" "$*" "$CC_C_OFF"; }
cc_ok()      { CC_PASS=$((CC_PASS + 1)); printf '  %sPASS%s  %s\n' "$CC_C_OK" "$CC_C_OFF" "$*"; }
cc_warn()    { CC_WARN=$((CC_WARN + 1)); printf '  %sWARN%s  %s\n' "$CC_C_WARN" "$CC_C_OFF" "$*"; }
# cc_skip TEXT: something an option told the run not to check; not counted.
cc_skip()    { printf '  SKIP  %s\n' "$*"; }
# cc_bad NAME [EXPLANATION]: a failed check; the explanation is what is printed.
cc_bad()     { CC_FAIL=$((CC_FAIL + 1)); CC_FAILED_CHECKS+=("[$1]"); printf '  %sFAIL%s  %s\n' "$CC_C_FAIL" "$CC_C_OFF" "${2:-$1}"; }

# cc_check DESCRIPTION COMMAND...: PASS when the command exits 0; on failure
# the last lines of its output are shown.
cc_check() {
    local desc="$1" out
    shift
    if out=$("$@" 2>&1); then
        cc_ok "$desc"
    else
        cc_bad "$desc"
        printf '%s\n' "$out" | tail -n 15 | sed 's/^/        | /'
    fi
}

# cc_level_at_least LEVEL: true when the run includes LEVEL.
cc_level_at_least() {
    case "$1" in
        image)   return 0 ;;
        project) [[ "$CC_LEVEL" == project || "$CC_LEVEL" == full ]] ;;
        full)    [[ "$CC_LEVEL" == full ]] ;;
    esac
}

# cc_missing NAME EXPLANATION: something per user that the bootstrap
# installs (an SDK, a cache): a warning for the image alone, a failure from
# --project on.
cc_missing() {
    if cc_level_at_least project; then cc_bad "$1" "$2"; else cc_warn "$2"; fi
}

cc_smoke_usage() {
    local handler
    cat <<USAGE
Usage: $CC_PROJECT-smoke-test [--project | --full] [--repo DIR]

  (no flag)    check the image and what the host passed in
  --project    also check the checkout and build it
  --full       also run what the project's CI runs
  --repo DIR   checkout to check (default: the git top level of the current
               directory)
USAGE
    for handler in "${CC_SMOKE_USAGE_HANDLERS[@]}"; do "$handler"; done
    echo "  -h, --help   show this help"
}

cc_smoke_parse() {
    local handler
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --project)  CC_LEVEL="project" ;;
            --full)     CC_LEVEL="full" ;;
            --repo)     [[ $# -ge 2 ]] || { echo "--repo needs a directory" >&2; exit 2; }
                        CC_REPO_DIR="$2"; shift ;;
            --repo=*)   CC_REPO_DIR="${1#*=}" ;;
            -h|--help)  cc_smoke_usage; exit 0 ;;
            *)
                CC_SHIFT=0
                for handler in "${CC_SMOKE_OPTION_HANDLERS[@]}"; do
                    "$handler" "$@"
                    [[ "$CC_SHIFT" -gt 0 ]] && break
                done
                if [[ "$CC_SHIFT" -eq 0 ]]; then
                    echo "Unknown option: $1" >&2
                    cc_smoke_usage >&2
                    exit 2
                fi
                shift $((CC_SHIFT - 1)) ;;
        esac
        shift
    done
}

# ---------------------------------------------------------------------------
# Common sections
# ---------------------------------------------------------------------------

cc_smoke_environment() {
    local charmap
    cc_section "User and environment"
    if [[ "$(id -u)" -ne 0 ]]; then
        cc_ok "running as non-root user '$(id -un)' (uid $(id -u))"
    else
        cc_bad "non-root user" "running as root: start the container as the development user (uid 1000)"
    fi
    if [[ -n "${HOME:-}" && -d "$HOME" && -w "$HOME" ]]; then
        cc_ok "HOME ($HOME) exists and is writable"
    else
        cc_bad "writable HOME" "HOME '${HOME:-<unset>}' is missing or not writable"
    fi
    if [[ ${#CC_MISSING_ENV[@]} -eq 0 ]]; then
        cc_ok "image environment variables present in this shell"
    elif [[ -r "/etc/profile.d/10-$CC_PROJECT.sh" ]]; then
        cc_warn "this shell lacked ${CC_MISSING_ENV[*]} (entered without the image's ENV: su -, SSH, a terminal integration?). Defaults loaded for this run; a login shell (bash -l) has them"
    else
        cc_bad "image environment" "this shell lacks ${CC_MISSING_ENV[*]} and the image has no /etc/profile.d/10-$CC_PROJECT.sh"
    fi
    charmap=$(locale charmap 2>/dev/null || true)
    if [[ "$charmap" == "UTF-8" ]]; then
        cc_ok "locale charmap is UTF-8 (LANG=${LANG:-unset})"
    else
        cc_bad "UTF-8 locale" "locale charmap is '$charmap', expected UTF-8"
    fi
}

cc_git_works() {
    local r="$CC_WORK/git-basic"
    git init -q -b main "$r" \
        && printf 'hello\n' > "$r/a.txt" \
        && git -C "$r" add a.txt \
        && git -C "$r" -c user.name=smoke -c user.email=smoke@example.invalid commit -q -m init \
        && [[ "$(git -C "$r" rev-list --count HEAD)" == 1 ]]
}

cc_filter_repo_works() {
    local r="$CC_WORK/git-filter"
    git init -q -b main "$r" || return 1
    printf 'keep\n' > "$r/keep.txt"
    printf 'secret\n' > "$r/secret.txt"
    git -C "$r" add . || return 1
    git -C "$r" -c user.name=smoke -c user.email=smoke@example.invalid commit -q -m init || return 1
    git -C "$r" filter-repo --force --quiet --invert-paths --path secret.txt || return 1
    [[ -z "$(git -C "$r" log --all --format= --name-only -- secret.txt)" ]] \
        && [[ -n "$(git -C "$r" ls-files keep.txt)" ]]
}

cc_rg_works() {
    local d="$CC_WORK/rg"
    mkdir -p "$d" \
        && printf 'alpha\nneedle 42\nomega\n' > "$d/f.txt" \
        && [[ "$(rg --no-filename --no-line-number 'needle \d+' "$d")" == "needle 42" ]]
}

cc_vim_works() {
    local f="$CC_WORK/vim.txt"
    printf 'one\n' > "$f" \
        && vim -N -u NONE -i NONE -es -c 'normal! Gotwo' -c 'wq' "$f" </dev/null \
        && [[ "$(cat "$f")" == $'one\ntwo' ]]
}

cc_just_works() {
    local d="$CC_WORK/just"
    mkdir -p "$d" \
        && printf 'greet name="world":\n    @echo "hello {{name}}"\n' > "$d/justfile" \
        && [[ "$(just --justfile "$d/justfile" --working-directory "$d" greet smoke)" == "hello smoke" ]]
}

cc_smoke_tools() {
    local tool
    cc_section "Command-line tools"
    for tool in "${CC_REQUIRED_TOOLS[@]}" "${CC_EXTRA_TOOLS[@]}"; do
        if command -v "$tool" >/dev/null 2>&1; then
            case "$tool" in
                zip|unzip) cc_ok "$tool on PATH: $(cc_tool_version "$tool" -v)" ;;
                just|xvfb-run|dbus-run-session) cc_ok "$tool on PATH" ;;
                *)         cc_ok "$tool on PATH: $(cc_tool_version "$tool")" ;;
            esac
        elif [[ "$tool" == git-filter-repo ]] && git filter-repo --version >/dev/null 2>&1; then
            # Fedora installs it in git's exec path, not on PATH.
            cc_ok "git-filter-repo in git's exec path: $(git filter-repo --version 2>&1)"
        else
            cc_bad "$tool installed" "$tool not found on PATH"
        fi
    done
    cc_check "git can init, add and commit" cc_git_works
    cc_check "git filter-repo rewrites history (drops a path)" cc_filter_repo_works
    cc_check "ripgrep finds a pattern" cc_rg_works
    cc_check "vim edits a file in Ex mode" cc_vim_works
    cc_check "just runs a recipe with an argument" cc_just_works
    cc_check "gh runs (help, no network)" gh help
    if gh auth status >/dev/null 2>&1 || [[ -n "${GH_TOKEN:-}${GITHUB_TOKEN:-}" ]]; then
        cc_ok "gh is authenticated (or a GH_TOKEN/GITHUB_TOKEN is set)"
    else
        cc_warn "gh is not authenticated: run '$CC_PROJECT-bootstrap' (or 'gh auth login') when you need GitHub"
    fi
}

# Display, GPU and session bus are optional: builds and tests run headless.
cc_smoke_host() {
    local node
    cc_section "Host integration"
    if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        if command -v wayland-info >/dev/null 2>&1; then
            cc_check "Wayland display reachable (wayland-info)" wayland-info
        else
            cc_ok "Wayland display set (WAYLAND_DISPLAY=$WAYLAND_DISPLAY)"
        fi
    elif [[ -n "${DISPLAY:-}" ]]; then
        cc_ok "X11 display set (DISPLAY=$DISPLAY)"
    else
        cc_warn "no display: GUI programs can only run headless"
    fi
    node=$(compgen -G '/dev/dri/renderD*' | head -n 1)
    if [[ -n "$node" ]]; then
        cc_ok "GPU render node present ($node)"
    else
        cc_warn "no GPU render node: rendering falls back to software"
    fi
    if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        cc_ok "session D-Bus available"
    else
        cc_warn "no session D-Bus: run programs that need one under dbus-run-session"
    fi
}

cc_smoke_repository() {
    cc_section "Repository"
    [[ -n "$CC_REPO_DIR" ]] || CC_REPO_DIR=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
    if ! cc_is_checkout "$CC_REPO_DIR"; then
        cc_bad "repository" "'$CC_REPO_DIR' is not a $CC_PROJECT checkout: run '$CC_PROJECT-bootstrap --clone' or pass --repo DIR"
        return 1
    fi
    cc_ok "$CC_PROJECT checkout found at $CC_REPO_DIR"
    cd "$CC_REPO_DIR" || return 1
    if git status --porcelain >/dev/null 2>&1; then
        cc_ok "git can read the checkout"
    else
        cc_bad "git safe.directory" "git refuses the checkout: run '$CC_PROJECT-bootstrap' (adds it to safe.directory)"
    fi
    if [[ -w "$CC_REPO_DIR" ]]; then
        cc_ok "checkout is writable by $(id -un)"
    else
        cc_bad "writable checkout" "$CC_REPO_DIR is not writable by $(id -un): with rootless Podman use --userns=keep-id:uid=1000,gid=1000"
    fi
}

# cc_seed_smoke LABEL SEED TARGET: the image carries the seed, and the
# bootstrap has copied it into the user's home (a warning if not yet).
cc_seed_smoke() {
    local label="$1" seed="$2" target="$3"
    if [[ -z "$(find "$seed" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
        cc_bad "$label seed" "no $label seed in $seed: rebuild or pull the image"
    elif [[ -n "$(find "$target" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
        cc_ok "$label seeded in the image and present in $target"
    else
        cc_warn "$label is not in $target yet: run '$CC_PROJECT-bootstrap' (copies the seed) or the first use downloads it"
    fi
}

cc_smoke_summary() {
    printf '\n%sSummary (%s level):%s %d passed, %d warnings, %d failed\n' \
        "$CC_C_HEAD" "$CC_LEVEL" "$CC_C_OFF" "$CC_PASS" "$CC_WARN" "$CC_FAIL"
    if [[ "$CC_FAIL" -gt 0 ]]; then
        printf '%sFailed:%s %s\n' "$CC_C_FAIL" "$CC_C_OFF" "${CC_FAILED_CHECKS[*]}"
        return 1
    fi
    echo "The development environment is healthy."
}

# cc_smoke_main "$@": parse the options and run every section.
cc_smoke_main() {
    local v
    : "${CC_PROJECT:?CC_PROJECT must be set before sourcing lib/smoke.sh}"
    declare -F cc_is_checkout >/dev/null || { echo "cc_is_checkout is not defined" >&2; exit 2; }
    set -uo pipefail
    cc_smoke_parse "$@"
    # Record what the calling shell lacked, then load the image's defaults so
    # the checks test the installation rather than the entry point.
    CC_MISSING_ENV=()
    for v in "${CC_ENV_VARS[@]}"; do
        [[ -n "${!v:-}" ]] || CC_MISSING_ENV+=("$v")
    done
    cc_load_profile "$CC_PROJECT"
    CC_WORK=$(mktemp -d "${TMPDIR:-/tmp}/$CC_PROJECT-smoke.XXXXXX")
    trap 'rm -rf "$CC_WORK"' EXIT

    cc_smoke_environment
    cc_smoke_tools
    if declare -F cc_smoke_image >/dev/null; then cc_smoke_image; fi
    cc_smoke_host
    if cc_level_at_least project && cc_smoke_repository; then
        if declare -F cc_smoke_project >/dev/null; then cc_smoke_project; fi
    fi
    cc_smoke_summary
}
