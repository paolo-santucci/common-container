#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# install/base-ubuntu.sh [PACKAGE...] — the packages every Ubuntu-based
# development image carries (RULES.md, "Required packages"), the project's
# extra packages given as arguments, and gh from GitHub's apt repository
# (Ubuntu's package lags behind). Run as root in a Containerfile:
#
#   COPY container/common/install/ /tmp/cc-install/
#   RUN /tmp/cc-install/base-ubuntu.sh openjdk-17-jdk-headless lcov
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

required=(git git-filter-repo vim ripgrep just)
base=(bash-completion ca-certificates curl file gnupg jq less locales openssh-client
      procps python3 shellcheck unzip xz-utils zip)

apt-get update
apt-get install -y --no-install-recommends "${required[@]}" "${base[@]}" "$@"

install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    -o /etc/apt/keyrings/githubcli-archive-keyring.gpg
chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    > /etc/apt/sources.list.d/github-cli.list
apt-get update
apt-get install -y --no-install-recommends gh

rm -rf /var/lib/apt/lists/*
for tool in git gh git-filter-repo vim rg just; do
    command -v "$tool" >/dev/null || { echo "required tool missing after install: $tool" >&2; exit 1; }
done
