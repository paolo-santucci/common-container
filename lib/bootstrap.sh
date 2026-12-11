# shellcheck shell=bash
# Library: its functions and variables are used by the scripts that source it.
# shellcheck disable=SC2034,SC2317,SC2329
# SPDX-License-Identifier: AGPL-3.0-only
#
# lib/bootstrap.sh — the framework behind every `<project>-bootstrap`.
# Sourced by the project's container/bootstrap.sh; see templates/bootstrap.sh
# and RULES.md ("Bootstrap").
#
# The project script sets, before sourcing this file:
#   CC_PROJECT        project name: image, commands, profile (required)
#   CC_REPO_URL       clone URL for --clone (required)
#   CC_REPO_BRANCH    branch to clone (optional; empty = remote default)
# and defines:
#   cc_is_checkout DIR    true when DIR is a checkout of the project (required)
#   cc_project_steps      the project's own steps (optional), run after the
#                         common ones and before the smoke test
#
# Stack modules (stacks/*/bootstrap.sh) and the project can add options:
#   CC_OPTION_HANDLERS+=(fn)   fn "$@" sets CC_SHIFT to the number of
#                              arguments it consumed (0 = not its option)
#   CC_USAGE_HANDLERS+=(fn)    fn prints its lines of the --help text
#
# Then the project script calls:  cc_bootstrap_main "$@"
#
# Common steps, in order: environment, git identity, GitHub CLI, checkout
# (found or cloned), git safe.directory, the project steps, the smoke test,
# a summary. Every step checks before it changes anything, so a bootstrap can
# run any number of times; it never needs root.

# shellcheck source=lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

CC_INTERACTIVE="auto"
CC_SKIP_PROJECT=0
CC_SKIP_SMOKE=0
CC_SMOKE_LEVEL=""
CC_REPO_DIR=""
CC_CLONE_DIR=""
CC_GH_READY=0
CC_TODOS=()
CC_ERRORS=()
CC_SMOKE_RC=0
# Modules sourced after this file append to these.
CC_OPTION_HANDLERS=()
CC_USAGE_HANDLERS=()

cc_step()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
cc_info()  { printf '    %s\n' "$*"; }
cc_todo()  { CC_TODOS+=("$*"); printf '    \033[33mTODO\033[0m %s\n' "$*"; }
cc_error() { CC_ERRORS+=("$*"); printf '    \033[31mERROR\033[0m %s\n' "$*" >&2; }

# cc_ask PROMPT VAR: read one line from the terminal into VAR.
cc_ask() {
    local _reply
    read -r -p "    $1" _reply </dev/tty || return 1
    printf -v "$2" '%s' "$_reply"
}

# cc_interactive: true when the bootstrap may prompt.
cc_interactive() { [[ "$CC_INTERACTIVE" == 1 ]]; }

# cc_show_tail TEXT: the last lines of a command's output, indented.
cc_show_tail() { printf '%s\n' "$1" | tail -n "${2:-15}" | sed 's/^/        | /'; }

cc_bootstrap_usage() {
    cat <<USAGE
Usage: $CC_PROJECT-bootstrap [options]

  --non-interactive    never prompt; steps that need input are reported instead
  --interactive        prompt even when stdin does not look like a terminal
  --repo DIR           the checkout (default: git top level of the current
                       directory, then /workspace, then ~/$CC_PROJECT)
  --clone[=DIR]        clone the repository into DIR (default ~/$CC_PROJECT)
                       when no checkout is found${CC_REPO_BRANCH:+ (branch $CC_REPO_BRANCH)}
  --skip-project-setup skip the project's own steps
  --skip-smoke-test    do not run $CC_PROJECT-smoke-test at the end
  --smoke-level LEVEL  image | project | full  (default: image)
USAGE
    local handler
    for handler in "${CC_USAGE_HANDLERS[@]}"; do "$handler"; done
    echo "  -h, --help           show this help"
}

cc_bootstrap_parse() {
    local handler
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --non-interactive) CC_INTERACTIVE=0 ;;
            --interactive)     CC_INTERACTIVE=1 ;;
            --skip-project-setup) CC_SKIP_PROJECT=1 ;;
            --skip-smoke-test) CC_SKIP_SMOKE=1 ;;
            --smoke-level)     [[ $# -ge 2 ]] || { echo "--smoke-level needs a value" >&2; exit 2; }
                               CC_SMOKE_LEVEL="$2"; shift ;;
            --smoke-level=*)   CC_SMOKE_LEVEL="${1#*=}" ;;
            --repo)            [[ $# -ge 2 ]] || { echo "--repo needs a directory" >&2; exit 2; }
                               CC_REPO_DIR="$2"; shift ;;
            --repo=*)          CC_REPO_DIR="${1#*=}" ;;
            --clone)           CC_CLONE_DIR="$HOME/$CC_PROJECT" ;;
            --clone=*)         CC_CLONE_DIR="${1#*=}" ;;
            -h|--help)         cc_bootstrap_usage; exit 0 ;;
            *)
                CC_SHIFT=0
                for handler in "${CC_OPTION_HANDLERS[@]}"; do
                    "$handler" "$@"
                    [[ "$CC_SHIFT" -gt 0 ]] && break
                done
                if [[ "$CC_SHIFT" -eq 0 ]]; then
                    echo "Unknown option: $1" >&2
                    cc_bootstrap_usage >&2
                    exit 2
                fi
                shift $((CC_SHIFT - 1)) ;;
        esac
        shift
    done
    case "$CC_SMOKE_LEVEL" in
        ""|image|project|full) ;;
        *) echo "--smoke-level must be image, project or full" >&2; exit 2 ;;
    esac
    if [[ "$CC_INTERACTIVE" == "auto" ]]; then
        if [[ -t 0 && -t 1 ]]; then CC_INTERACTIVE=1; else CC_INTERACTIVE=0; fi
    fi
}

cc_step_environment() {
    cc_step "Environment"
    if cc_in_container; then
        cc_info "running inside a container ($(id -un), uid $(id -u), HOME=$HOME)"
    else
        cc_info "not inside a container: the script still works, but it is meant for the $CC_PROJECT image"
    fi
    [[ "$(id -u)" -ne 0 ]] || cc_error "running as root: run the bootstrap as the development user"
}

cc_step_git_identity() {
    local name email
    cc_step "git: identity"
    name=$(git config --global user.name 2>/dev/null || true)
    email=$(git config --global user.email 2>/dev/null || true)
    if [[ -n "$name" && -n "$email" ]]; then
        cc_info "user.name / user.email already set ($name)"
    elif cc_interactive; then
        [[ -n "$name" ]]  || { cc_ask "git user.name: " name  && [[ -n "$name" ]]  && git config --global user.name "$name"; }
        [[ -n "$email" ]] || { cc_ask "git user.email: " email && [[ -n "$email" ]] && git config --global user.email "$email"; }
        if [[ -n "$(git config --global user.name)" && -n "$(git config --global user.email)" ]]; then
            cc_info "git identity saved"
        else
            cc_todo "git identity incomplete: git config --global user.name '...' ; git config --global user.email '...'"
        fi
    else
        cc_todo "set your git identity: git config --global user.name '...' ; git config --global user.email '...'"
    fi
    # Defaults that never override what the user configured.
    git config --global --get init.defaultBranch >/dev/null 2>&1 || git config --global init.defaultBranch main
    git config --global --get core.editor       >/dev/null 2>&1 || git config --global core.editor vim
}

cc_step_github_cli() {
    cc_step "GitHub CLI"
    if [[ -n "${GH_TOKEN:-}${GITHUB_TOKEN:-}" ]]; then
        cc_info "using the token from GH_TOKEN/GITHUB_TOKEN"
        CC_GH_READY=1
    elif gh auth status >/dev/null 2>&1; then
        cc_info "already authenticated: $(gh auth status 2>&1 | grep -m1 -oE 'account [^ ]+' || echo ok)"
        CC_GH_READY=1
    elif cc_interactive; then
        cc_info "starting 'gh auth login' (choose GitHub.com, HTTPS, login with a web browser)"
        if gh auth login --hostname github.com --git-protocol https </dev/tty; then
            gh auth setup-git && cc_info "gh is now git's credential helper for github.com"
            CC_GH_READY=1
        else
            cc_todo "GitHub CLI not authenticated: run 'gh auth login && gh auth setup-git'"
        fi
    else
        cc_todo "authenticate the GitHub CLI: gh auth login && gh auth setup-git"
    fi
}

cc_step_checkout() {
    local candidate branch_args=()
    cc_step "Checkout"
    if [[ -z "$CC_REPO_DIR" ]]; then
        for candidate in \
            "$(git rev-parse --show-toplevel 2>/dev/null || true)" \
            "$(pwd)" \
            /workspace \
            "$HOME/$CC_PROJECT"; do
            if [[ -n "$candidate" ]] && cc_is_checkout "$candidate"; then CC_REPO_DIR="$candidate"; break; fi
        done
    fi
    if [[ -z "$CC_REPO_DIR" && -n "$CC_CLONE_DIR" ]]; then
        [[ -n "${CC_REPO_BRANCH:-}" ]] && branch_args=(--branch "$CC_REPO_BRANCH")
        if [[ -e "$CC_CLONE_DIR" ]] && ! cc_is_checkout "$CC_CLONE_DIR"; then
            cc_error "$CC_CLONE_DIR exists and is not a $CC_PROJECT checkout: choose another directory with --clone=DIR"
        elif cc_is_checkout "$CC_CLONE_DIR"; then
            CC_REPO_DIR="$CC_CLONE_DIR"
        else
            cc_info "cloning $CC_REPO_URL into $CC_CLONE_DIR"
            if ((CC_GH_READY)) && gh repo clone "$CC_REPO_URL" "$CC_CLONE_DIR" -- "${branch_args[@]}" >/dev/null 2>&1; then
                CC_REPO_DIR="$CC_CLONE_DIR"
            elif git clone --quiet "${branch_args[@]}" "$CC_REPO_URL" "$CC_CLONE_DIR"; then
                CC_REPO_DIR="$CC_CLONE_DIR"
            else
                cc_error "could not clone $CC_REPO_URL (network? a private repository needs 'gh auth login' first)"
            fi
        fi
    fi
    if [[ -n "$CC_REPO_DIR" ]] && cc_is_checkout "$CC_REPO_DIR"; then
        CC_REPO_DIR=$(cd "$CC_REPO_DIR" && pwd -P)
        cc_info "checkout: $CC_REPO_DIR"
    else
        CC_REPO_DIR=""
        cc_todo "no $CC_PROJECT checkout found: run '$CC_PROJECT-bootstrap --clone' (clones into ~/$CC_PROJECT) or pass --repo DIR"
    fi
}

cc_step_safe_directory() {
    cc_step "git: safe.directory"
    if [[ -z "$CC_REPO_DIR" ]]; then
        cc_info "skipped (no checkout)"
    elif git -C "$CC_REPO_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        cc_info "git can read the checkout"
    else
        git config --global --add safe.directory "$CC_REPO_DIR"
        cc_info "marked safe: $CC_REPO_DIR (it belongs to $(stat -c '%U' "$CC_REPO_DIR"))"
    fi
}

# cc_seed_step LABEL SEED TARGET: copy a cache seeded in the image (pub,
# crates, npm, Gradle distributions) into the user's persistent home.
cc_seed_step() {
    local label="$1" seed="$2" target="$3"
    if [[ ! -d "$seed" ]]; then
        cc_info "no $label seed in this image ($seed): the first use downloads everything"
        return 0
    fi
    cc_seed_copy "$seed" "$target"
    case $? in
        0) cc_info "$label copied from the image into $target" ;;
        1) cc_info "$label already in $target" ;;
        *) cc_error "could not copy the $label into $target" ;;
    esac
}

cc_step_smoke_test() {
    local smoke args=()
    CC_SMOKE_RC=0
    ((CC_SKIP_SMOKE)) && return 0
    cc_step "Smoke test"
    smoke=$(command -v "$CC_PROJECT-smoke-test" || echo "$(dirname "$(readlink -f "${BASH_SOURCE[-1]}")")/smoke-test.sh")
    case "$CC_SMOKE_LEVEL" in
        project) args+=(--project) ;;
        full)    args+=(--full) ;;
    esac
    [[ -n "$CC_REPO_DIR" ]] && args+=(--repo "$CC_REPO_DIR")
    bash "$smoke" "${args[@]}" || CC_SMOKE_RC=$?
}

cc_step_summary() {
    local item
    cc_step "Bootstrap summary"
    if [[ ${#CC_TODOS[@]} -gt 0 ]]; then
        cc_info "Still to do by hand:"
        for item in "${CC_TODOS[@]}"; do cc_info "  - $item"; done
    fi
    if [[ ${#CC_ERRORS[@]} -gt 0 || "${CC_SMOKE_RC:-0}" -ne 0 ]]; then
        for item in "${CC_ERRORS[@]}"; do cc_info "  ! $item"; done
        [[ "${CC_SMOKE_RC:-0}" -ne 0 ]] && cc_info "  ! the smoke test failed (see above)"
        return 1
    fi
    cc_info "Done. Run '$CC_PROJECT-bootstrap' again any time; it only changes what is missing."
}

# cc_bootstrap_main "$@": parse the options and run every step.
cc_bootstrap_main() {
    : "${CC_PROJECT:?CC_PROJECT must be set before sourcing lib/bootstrap.sh}"
    : "${CC_REPO_URL:?CC_REPO_URL must be set before sourcing lib/bootstrap.sh}"
    declare -F cc_is_checkout >/dev/null || { echo "cc_is_checkout is not defined" >&2; exit 2; }
    set -uo pipefail
    cc_bootstrap_parse "$@"
    cc_load_profile "$CC_PROJECT"
    cc_step_environment
    cc_step_git_identity
    cc_step_github_cli
    cc_step_checkout
    cc_step_safe_directory
    if ((CC_SKIP_PROJECT)); then
        cc_step "Project set-up"
        cc_info "skipped (--skip-project-setup)"
    elif declare -F cc_project_steps >/dev/null; then
        cc_project_steps
    fi
    cc_step_smoke_test
    cc_step_summary
}
