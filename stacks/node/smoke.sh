# shellcheck shell=bash
# SPDX-License-Identifier: AGPL-3.0-only
# shellcheck disable=SC2034,SC2317,SC2329
#
# stacks/node/smoke.sh — checks for Node.js installed by
# stacks/node/install.sh.
#
#   cc_node_smoke MAJOR   node is MAJOR.x and runs an ES module; npm runs
#
# Sourced after lib/smoke.sh.

cc_node_works() {
    printf 'import { createHash } from "node:crypto";\nconsole.log(createHash("sha256").update("cc").digest("hex").slice(0, 8));\n' > "$CC_WORK/hello.mjs" \
        && [[ "$(node "$CC_WORK/hello.mjs")" == "$(printf 'cc' | sha256sum | cut -c1-8)" ]]
}

cc_node_smoke() {
    local major="$1" nv
    cc_section "Node.js"
    nv=$(node --version 2>/dev/null)
    if [[ "$nv" == "v$major".* ]]; then
        cc_ok "Node.js $nv"
    elif [[ -n "$nv" ]]; then
        cc_bad "Node.js $major" "Node.js is $nv, expected $major.x"
    else
        cc_bad "node" "node does not run"
    fi
    cc_check "node runs an ES module" cc_node_works
    cc_check "npm runs" npm --version
}
