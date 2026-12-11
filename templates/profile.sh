# shellcheck shell=sh
# SPDX-License-Identifier: @SPDX@
#
# container/profile.sh — installed as /etc/profile.d/10-@PROJECT@.sh by
# container/common/install/profile.sh. Restores the image environment for
# shells that do not inherit it (su -, SSH, terminal integrations) and sets
# what depends on $HOME. Never overrides a value that is already set. POSIX sh.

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
