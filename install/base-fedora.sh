#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# install/base-fedora.sh [PACKAGE...] — the packages every Fedora-based
# development image carries (RULES.md, "Required packages") plus the
# project's extra packages given as arguments. gh is in Fedora's own
# repositories. Run as root in a Containerfile:
#
#   COPY container/common/install/ /tmp/cc-install/
#   RUN /tmp/cc-install/base-fedora.sh gtk3-devel cmake
set -euo pipefail

required=(git gh git-filter-repo vim-enhanced ripgrep just)
base=(bash-completion ca-certificates curl file findutils gnupg2 glibc-langpack-en jq
      less openssh-clients procps-ng python3 ShellCheck shadow-utils tar unzip which
      xz zip)

dnf -y install "${required[@]}" "${base[@]}" "$@"
dnf clean all
rm -rf /var/cache/dnf /var/cache/libdnf5

# Fedora installs git-filter-repo in git's exec path rather than on PATH.
git filter-repo --version >/dev/null
for tool in git gh vim rg just; do
    command -v "$tool" >/dev/null || { echo "required tool missing after install: $tool" >&2; exit 1; }
done
