#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
#
# android-headless — the Android emulator without a window, inside the
# project's container, for coding agents and scripts. Installed as
# /usr/local/bin/android-headless by the images that use
# stacks/android-emulator (guide: docs/android-headless-emulator.md).
#
#   android-headless start [AVD] [--timeout SECONDS] [-- EMULATOR-ARGS...]
#       start the emulator in the background and wait until Android has
#       booted; prints the adb serial. Without AVD: ANDROID_HEADLESS_AVD, or
#       the only AVD there is. Does nothing if it is already running.
#   android-headless status
#       exit 0 when booted, 1 when not running, 2 while booting
#   android-headless screenshot [FILE]
#       save the screen as PNG (default ./screenshot-YYYYMMDD-HHMMSS.png)
#       and print the path
#   android-headless stop
#       shut the emulator down
#
# Environment: ANDROID_HOME (default ~/Android/Sdk), ANDROID_HEADLESS_AVD,
# ANDROID_HEADLESS_PORT (console port, even, default 5554: serial
# emulator-5554), ANDROID_HEADLESS_GPU (default swiftshader_indirect),
# ANDROID_EMULATOR_KEEP_TCMALLOC=1 (do not preload glibc's allocator).
# The log is in ~/.local/state/android-headless/emulator.log.
set -uo pipefail

ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
emulator="$ANDROID_HOME/emulator/emulator"
adb="$ANDROID_HOME/platform-tools/adb"
port="${ANDROID_HEADLESS_PORT:-5554}"
serial="emulator-$port"
state="${XDG_STATE_HOME:-$HOME/.local/state}/android-headless"
pidfile="$state/emulator.pid"
log="$state/emulator.log"

die()  { printf 'android-headless: %s\n' "$*" >&2; exit 1; }
note() { printf 'android-headless: %s\n' "$*" >&2; }

usage() { sed -n '4,25p' "$0" | sed 's/^# \{0,1\}//'; }

# The emulator links its own tcmalloc, which recurses until the stack
# overflows when a library with large dynamic TLS (NVIDIA's GL/Vulkan driver)
# is loaded: the emulator boots, then dies with SIGSEGV a few seconds later.
# Preloading glibc makes malloc and realloc resolve to glibc's allocator,
# which avoids it (docs/android-headless-emulator.md, "Troubleshooting").
# ANDROID_EMULATOR_KEEP_TCMALLOC=1 turns the preload off.
glibc_preload() {
    local libc
    [[ "${ANDROID_EMULATOR_KEEP_TCMALLOC:-0}" == 1 ]] && return 0
    libc="/lib/$(uname -m)-linux-gnu/libc.so.6"
    [[ -e "$libc" ]] || return 0
    case ":${LD_PRELOAD:-}:" in *":$libc:"*) return 0 ;; esac
    export LD_PRELOAD="$libc${LD_PRELOAD:+:$LD_PRELOAD}"
}

# running: the emulator this command started is alive.
running() {
    local pid
    [[ -r "$pidfile" ]] || return 1
    pid=$(<"$pidfile")
    [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null \
        && grep -qa emulator "/proc/$pid/cmdline" 2>/dev/null
}

booted() {
    [[ "$("$adb" -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]
}

need_tools() {
    [[ -x "$emulator" ]] || die "the emulator is not installed in $ANDROID_HOME: run the project's bootstrap in a container created with --kvm"
    [[ -x "$adb" ]] || die "adb is not installed in $ANDROID_HOME/platform-tools: run the project's bootstrap"
}

cmd_start() {
    local avd="${ANDROID_HEADLESS_AVD:-}" timeout=600 extra=() avds avd_dir pid waited=0
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --timeout)   [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]] || die "--timeout needs a number of seconds"
                         timeout="$2"; shift ;;
            --timeout=*) timeout="${1#*=}"; [[ "$timeout" =~ ^[0-9]+$ ]] || die "--timeout needs a number of seconds" ;;
            --)          shift; extra=("$@"); break ;;
            -*)          die "unknown option: $1" ;;
            *)           avd="$1" ;;
        esac
        shift
    done
    need_tools
    [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]] \
        || die "no usable /dev/kvm: the container must be created with KVM (airtight-box --kvm)"
    if running; then
        if booted; then
            note "already running"
            echo "$serial"
            return 0
        fi
        note "already starting; waiting for the boot"
    else
        if [[ -z "$avd" ]]; then
            mapfile -t avds < <("$emulator" -list-avds 2>/dev/null)
            case ${#avds[@]} in
                0) die "no AVD: run the project's bootstrap (it creates one)" ;;
                1) avd="${avds[0]}" ;;
                *) die "several AVDs (${avds[*]}): name one, or set ANDROID_HEADLESS_AVD" ;;
            esac
        fi
        mkdir -p "$state" || die "cannot create $state"
        # A container stopped under a running emulator leaves its AVD locked
        # ("Running multiple emulators with the same AVD"). Clear the locks
        # only when no emulator process uses this AVD.
        avd_dir="${ANDROID_AVD_HOME:-${ANDROID_USER_HOME:-$HOME/.android}/avd}/$avd.avd"
        if ! pgrep -f -- "-avd $avd" >/dev/null 2>&1; then
            rm -rf -- "$avd_dir"/*.lock
        fi
        "$adb" start-server >/dev/null 2>&1 || die "adb could not start its server"
        # setsid: the emulator outlives the terminal or agent that started it.
        # The subshell keeps the preload away from this script's own adb calls;
        # exec keeps $! the emulator's pid.
        (
            glibc_preload
            exec setsid "$emulator" -avd "$avd" -port "$port" -no-window -no-audio \
                -no-boot-anim -no-metrics -no-snapshot-save \
                -gpu "${ANDROID_HEADLESS_GPU:-swiftshader_indirect}" "${extra[@]}"
        ) >"$log" 2>&1 </dev/null &
        echo "$!" > "$pidfile"
        note "starting $avd as $serial (log: $log)"
    fi
    pid=$(<"$pidfile")
    # sys.boot_completed, not init.svc.bootanim: without the boot animation
    # recent images never set the latter.
    while ! booted; do
        if ! kill -0 "$pid" 2>/dev/null; then
            rm -f "$pidfile"
            tail -n 20 "$log" >&2
            die "the emulator exited before Android booted (log above, full log in $log)"
        fi
        if ((waited >= timeout)); then
            die "Android did not boot within ${timeout}s; the emulator is still running ('android-headless stop' stops it, $log has its log)"
        fi
        sleep 3
        waited=$((waited + 3))
    done
    note "booted in about ${waited}s"
    show_home
    echo "$serial"
}

# show_home: wake the screen, dismiss the lock screen, then wait (up to a
# minute) for a window to have the focus: right after the boot the screen
# stays black until the launcher draws, and a screenshot would show nothing.
show_home() {
    local i out
    "$adb" -s "$serial" shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
    "$adb" -s "$serial" shell wm dismiss-keyguard >/dev/null 2>&1 || true
    for ((i = 0; i < 30; i++)); do
        # Captured first: grep -q on a pipe would kill adb with SIGPIPE.
        out=$("$adb" -s "$serial" shell dumpsys window 2>/dev/null)
        if [[ "$out" == *"mCurrentFocus=Window{"* ]]; then
            return 0
        fi
        sleep 2
    done
    note "no window has the focus yet: a screenshot may still be black"
}

cmd_status() {
    if ! running; then
        echo "not running"
        return 1
    fi
    if booted; then
        echo "booted: $serial (pid $(<"$pidfile"))"
        return 0
    fi
    echo "booting: $serial (pid $(<"$pidfile"))"
    return 2
}

cmd_screenshot() {
    local file tmp magic
    file="${1:-screenshot-$(date +%Y%m%d-%H%M%S).png}"
    need_tools
    if ! running || ! booted; then
        die "the emulator is not running or has not booted: 'android-headless start' first"
    fi
    # Next to FILE, so the final rename stays on one file system and the
    # file gets the usual permissions (umask).
    tmp="$file.partial.$$"
    if ! "$adb" -s "$serial" exec-out screencap -p >"$tmp"; then
        rm -f "$tmp"
        die "screencap failed"
    fi
    magic=$(head -c 8 "$tmp" | od -An -tx1 | tr -d ' \n')
    if [[ "$magic" != 89504e470d0a1a0a ]]; then
        rm -f "$tmp"
        die "screencap did not return a PNG"
    fi
    mv -f "$tmp" "$file" || die "cannot write $file"
    echo "$file"
}

cmd_stop() {
    local pid i
    if ! running; then
        rm -f "$pidfile"
        echo "not running"
        return 0
    fi
    pid=$(<"$pidfile")
    "$adb" -s "$serial" emu kill >/dev/null 2>&1 || true
    for ((i = 0; i < 30; i++)); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 1
    done
    # The emulator leads its own process group (setsid): stop all of it.
    if kill -0 "$pid" 2>/dev/null; then
        kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
        sleep 5
        kill -KILL -- "-$pid" 2>/dev/null || true
    fi
    rm -f "$pidfile"
    echo "stopped"
}

case "${1:-}" in
    start)      shift; cmd_start "$@" ;;
    status)     shift; cmd_status ;;
    screenshot) shift; cmd_screenshot "$@" ;;
    stop)       shift; cmd_stop ;;
    -h|--help|help) usage ;;
    *)          usage >&2; exit 2 ;;
esac
