# shellcheck shell=sh
# SPDX-License-Identifier: AGPL-3.0-only
#
# Installed as /etc/profile.d/10-ccdemo.sh by install/profile.sh. Restores the
# image environment for shells that do not inherit it (su -, SSH, terminal
# integrations). A value that is already set is never overridden. POSIX sh.

export LANG="${LANG:-C.UTF-8}"
export RUSTUP_HOME="${RUSTUP_HOME:-/opt/rustup}"
case ":${PATH}:" in
    *":/opt/cargo/bin:"*) ;;
    *) PATH="/opt/cargo/bin:${PATH}" ;;
esac
case ":${PATH}:" in
    *":${HOME}/.cargo/bin:"*) ;;
    *) PATH="${HOME}/.cargo/bin:${PATH}" ;;
esac
export PATH
