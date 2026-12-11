# shellcheck shell=sh
# SPDX-License-Identifier: AGPL-3.0-only
#
# Installed as /etc/profile.d/10-android-dev-support.sh. distrobox enters
# with a login shell, which reads it. The SDK lives in the box's home
# (create the box with its own --home, see docs/android-dev-support.md).

export LANG="${LANG:-C.UTF-8}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"

case ":${PATH}:" in
    *":${ANDROID_HOME}/platform-tools:"*) ;;
    *) PATH="${HOME}/.local/bin:${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${ANDROID_HOME}/emulator:${PATH}" ;;
esac
export PATH
