#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# install/profile.sh NAME FILE — install the project's environment defaults
# (container/profile.sh) as /etc/profile.d/10-NAME.sh. Login shells read
# /etc/profile.d; interactive non-login shells read it through
# /etc/bash.bashrc on Debian/Ubuntu (hooked here) and through /etc/bashrc
# on Fedora (which already does). Run as root in a Containerfile.
set -euo pipefail
name="$1"
file="$2"
install -m 0644 "$file" "/etc/profile.d/10-$name.sh"
if [[ -f /etc/bash.bashrc ]] && ! grep -q "10-$name.sh" /etc/bash.bashrc; then
    printf '\n# %s development defaults (see /etc/profile.d/10-%s.sh)\n. /etc/profile.d/10-%s.sh\n' \
        "$name" "$name" "$name" >> /etc/bash.bashrc
fi
