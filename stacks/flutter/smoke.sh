# shellcheck shell=bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2034,SC2317,SC2329
#
# stacks/flutter/smoke.sh — checks for a Flutter SDK installed by
# stacks/flutter/install.sh.
#
#   cc_flutter_smoke [ENGINE...]   ENGINE: an artifact directory the image
#                                  must have precached, e.g.
#                                  android-arm64-release or linux-x64
#   cc_flutter_project_smoke PIN   at --project: the checkout's pin (a
#                                  version) matches the image
#
# Sourced after lib/smoke.sh.

cc_dart_works() {
    printf 'void main() { print([1, 2, 3].fold<int>(0, (a, b) => a + b)); }\n' > "$CC_WORK/hello.dart" \
        && [[ "$(cd "$CC_WORK" && dart run hello.dart)" == "6" ]]
}

cc_flutter_smoke() {
    local root="${FLUTTER_ROOT:-/opt/flutter}" want_version="" want_commit="" fv commit engine
    cc_section "Flutter and Dart"
    if [[ -r "$root/.cc-flutter" ]]; then
        want_version=$(sed -n 's/^VERSION=//p' "$root/.cc-flutter")
        want_commit=$(sed -n 's/^COMMIT=//p' "$root/.cc-flutter")
    fi
    fv=$(flutter --version --machine 2>/dev/null | jq -r '.frameworkVersion // empty' 2>/dev/null)
    if [[ -z "$fv" ]]; then
        cc_bad "flutter" "flutter does not run (FLUTTER_ROOT=$root)"
    elif [[ -z "$want_version" || "$fv" == "$want_version" ]]; then
        cc_ok "Flutter $fv${want_version:+, the version the image was built for}"
    else
        cc_bad "Flutter version" "Flutter is $fv but the image was built for $want_version (did someone run 'flutter upgrade'?)"
    fi
    commit=$(git -C "$root" rev-parse HEAD 2>/dev/null || true)
    if [[ -n "$want_commit" && "$want_commit" != unknown && "$commit" != "$want_commit" ]]; then
        cc_bad "Flutter commit" "Flutter is at '${commit:-?}', the image pinned $want_commit"
    fi
    CC_FLUTTER_VERSION="$fv"
    cc_check "dart runs a program" cc_dart_works
    for engine in "$@"; do
        if [[ -d "$root/bin/cache/artifacts/engine/$engine" ]]; then
            cc_ok "Flutter engine precached: $engine"
        else
            cc_bad "engine $engine" "no $engine engine in \$FLUTTER_ROOT/bin/cache: the first build would download it"
        fi
    done
    if [[ "${FLUTTER_SUPPRESS_ANALYTICS:-}" == "true" && "${DART_SUPPRESS_ANALYTICS:-}" == "true" ]]; then
        cc_ok "Flutter and Dart analytics suppressed"
    else
        cc_bad "analytics" "FLUTTER_SUPPRESS_ANALYTICS / DART_SUPPRESS_ANALYTICS are not 'true'"
    fi
    if [[ -w "$root/bin/cache" ]]; then
        cc_ok "the Flutter cache is writable by $(id -un)"
    else
        cc_warn "the Flutter cache is not writable by $(id -un) (uid $(id -u)): run the container as uid 1000"
    fi
    cc_seed_smoke "pub cache" /opt/pub-cache-seed "${PUB_CACHE:-$HOME/.pub-cache}"
}

cc_flutter_project_smoke() {
    local pin="$1"
    if [[ -z "$pin" ]]; then
        cc_warn "the checkout's Flutter pin could not be read"
    elif [[ "$pin" == "${CC_FLUTTER_VERSION:-}" ]]; then
        cc_ok "the checkout pins Flutter $pin, as the image"
    else
        cc_bad "Flutter pin" "the checkout pins Flutter $pin but the image has ${CC_FLUTTER_VERSION:-?}: pull a newer image"
    fi
}
