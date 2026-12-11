# shellcheck shell=sh
# SPDX-License-Identifier: AGPL-3.0-only
#
# Installed as /etc/profile.d/10-ccdroid.sh by install/profile.sh. The
# Android SDK lives in the home, so ANDROID_HOME can only be set here, not
# with ENV. A value that is already set is never overridden. POSIX sh.

export LANG="${LANG:-C.UTF-8}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
case ":${PATH}:" in
    *":${ANDROID_HOME}/platform-tools:"*) ;;
    *) PATH="${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${PATH}" ;;
esac
export PATH
