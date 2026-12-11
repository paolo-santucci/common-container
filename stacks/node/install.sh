#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# stacks/node/install.sh [MAJOR] — Node.js from nodejs.org into /opt/node:
# the latest release of MAJOR (default 22), verified against that release's
# SHASUMS256.txt. Run as root in a Containerfile; the image adds
# ENV PATH=/opt/node/bin:$PATH. The version is recorded in
# /opt/node/.cc-node for stacks/node/smoke.sh.
set -euo pipefail
major="${1:-22}"
base="https://nodejs.org/dist/latest-v${major}.x"
curl -fsSL --retry 3 -o /tmp/SHASUMS256.txt "$base/SHASUMS256.txt"
tarball=$(awk '/ node-v[0-9.]+-linux-x64\.tar\.xz$/ { print $2 }' /tmp/SHASUMS256.txt)
test -n "$tarball"
curl -fsSL --retry 3 -o "/tmp/$tarball" "$base/$tarball"
(cd /tmp && grep " ${tarball}\$" SHASUMS256.txt | sha256sum -c -)
install -d /opt/node
tar -xJf "/tmp/$tarball" -C /opt/node --strip-components=1
rm -f "/tmp/$tarball" /tmp/SHASUMS256.txt
/opt/node/bin/node --version | tee /opt/node/.cc-node
