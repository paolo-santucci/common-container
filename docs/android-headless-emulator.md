# The headless Android emulator, for agents

[`stacks/android-emulator`](../stacks/android-emulator) gives a project's
container an Android emulator **without a window**. Coding agents working
in the container start it, install the app they built, take screenshots to
check their work and run instrumented tests, without touching your
desktop and without leaving the container.

There are two emulators, for two jobs:

| | Headless, in the project's container | Windowed, in `android-dev-support` |
| --- | --- | --- |
| For | Agents and scripts | You, by hand |
| Where | The project's box (airtight-box `--kvm`) | The [`android-dev-support`](android-dev-support.md) distrobox |
| Rendering | Software (`swiftshader_indirect`): slower, fine for screenshots and tests | The GPU, with its own window |
| Started by | `android-headless start` | `android-emulator`, Android Studio |
| Project code | Runs here: the container is the sandbox | Never: the distrobox is not a sandbox |

- [How a project adopts it](#how-a-project-adopts-it)
- [Create the box](#create-the-box)
- [The `android-headless` command](#the-android-headless-command)
- [Typical agent session](#typical-agent-session)
- [Smoke tests and CI](#smoke-tests-and-ci)
- [Security and resources](#security-and-resources)
- [Troubleshooting](#troubleshooting)

## How a project adopts it

The emulator and its system image are Android SDK packages: their licence
forbids shipping them in an image, so the bootstrap installs them into the
home after the licences are accepted, like the rest of the SDK
([RULES.md](../RULES.md), section 6). The image only carries the system
libraries the emulator loads and the `android-headless` command.

**Containerfile** (Ubuntu images; after `install/base-ubuntu.sh`, and after
copying `lib/` and `stacks/`):

```dockerfile
RUN /usr/local/lib/common-container/install/android-emulator-runtime.sh
# ...
RUN ln -s /usr/local/lib/common-container/stacks/android-emulator/android-headless.sh \
        /usr/local/bin/android-headless
```

**`container/bootstrap.sh`**, after the Android SDK module:

```bash
. "$CC_ROOT/stacks/android-sdk/bootstrap.sh"
. "$CC_ROOT/stacks/android-emulator/bootstrap.sh"
CC_ANDROID_EMULATOR_API=35          # optional; see the table below
cc_project_steps() {
    cc_android_sdk_step
    cc_android_emulator_step
    # ...
}
```

**`container/smoke-test.sh`**, the same settings:

```bash
. "$CC_ROOT/stacks/android-sdk/smoke.sh"
. "$CC_ROOT/stacks/android-emulator/smoke.sh"
CC_ANDROID_EMULATOR_API=35
cc_smoke_image() {
    cc_android_sdk_smoke
    cc_android_emulator_smoke
    # ...
}
```

| Setting | Default | What |
| --- | --- | --- |
| `CC_ANDROID_EMULATOR_API` | `35` | API level of the system image |
| `CC_ANDROID_EMULATOR_IMAGE` | `system-images;android-<API>;google_apis;x86_64` | The sdkmanager package |
| `CC_ANDROID_EMULATOR_AVD` | `headless-api<API>` | The virtual device the bootstrap creates |
| `CC_ANDROID_EMULATOR_DEVICE` | `pixel_7` | Its avdmanager device profile |

The bootstrap step (`cc_android_emulator_step`):

1. without a usable `/dev/kvm`, installs nothing and leaves a TODO: the
   emulator cannot run without KVM, and the system image is over 1 GB;
2. after the Android SDK step and its licences, installs `platform-tools`,
   `emulator` and the system image when they are missing;
3. creates the AVD when it is missing.

It adds `--skip-android-emulator` to the bootstrap. A fixture project uses
all of this: [tests/android](../tests/android).

## Create the box

The box needs `/dev/kvm`, room for the emulator next to the build, and
enough processes (threads count):

```bash
airtight-box <project> --image ghcr.io/paolo-santucci/<project>:latest \
    --kvm --pids 4096 --memory 16g
```

`--kvm` runs the box in the `podman_isolated.process` SELinux domain:
install that policy once (airtight-box's README, "SELinux domain for
Wayland and KVM"). With plain Podman: `--device /dev/kvm`. Settings are
fixed when a box is created: an existing box is recreated with the same
name and image plus these options, and its home is kept.

Then run the bootstrap once more: it installs the emulator, the system
image and the AVD.

## The `android-headless` command

| Command | What it does |
| --- | --- |
| `android-headless start [AVD] [--timeout S] [-- ARGS]` | Starts the emulator in the background and waits until Android has booted (default timeout 600 s). Prints the adb serial, `emulator-5554`. Already running: returns at once |
| `android-headless status` | Exit 0 when booted, 1 when not running, 2 while booting |
| `android-headless screenshot [FILE]` | Saves the screen as PNG (default `./screenshot-YYYYMMDD-HHMMSS.png`) and prints the path |
| `android-headless stop` | Shuts the emulator down |

It runs the emulator with `-no-window -no-audio -no-boot-anim -no-metrics
-no-snapshot-save -gpu swiftshader_indirect`: every start is a cold boot,
so a test never inherits the state of the previous session. The emulator
keeps running after the terminal or the agent that started it ends, until
`android-headless stop` or the box stops. Its log is
`~/.local/state/android-headless/emulator.log`.

| Variable | Default | What |
| --- | --- | --- |
| `ANDROID_HEADLESS_AVD` | the only AVD | Which AVD to start |
| `ANDROID_HEADLESS_PORT` | `5554` | Console port (even); the serial is `emulator-<port>` |
| `ANDROID_HEADLESS_GPU` | `swiftshader_indirect` | The `-gpu` mode |

## Typical agent session

```bash
android-headless start                       # a cold boot: a few minutes
export ANDROID_SERIAL=emulator-5554
./gradlew :app:installDebug                  # or: adb install -r app.apk
adb shell am start -n com.example/.MainActivity
android-headless screenshot /tmp/home.png    # look at it, fix, repeat
./gradlew :app:connectedDebugAndroidTest     # instrumented tests
android-headless stop
```

With Flutter: `flutter run -d emulator-5554`, or `flutter build apk` and
`adb install`. `adb shell input tap X Y`, `input text` and `input keyevent`
drive the app; `adb logcat` shows its log.

## Smoke tests and CI

The smoke test checks the command, `/dev/kvm`, the emulator
(`-version`, `-accel-check`), that its binaries find every library they
link against, the system image and the AVD. Without `/dev/kvm` these are
warnings: the box was created without `--kvm`.

`<project>-smoke-test --emulator` also boots the emulator, checks that a
screenshot is a real PNG and stops it: a few minutes, and a failure when
the emulator cannot run there.

`<project>-smoke-test --skip-android` checks neither the SDK nor the
emulator, only that `android-headless` is on `PATH`: for a container
bootstrapped with `--skip-android-sdk --skip-android-emulator`. It cannot be
combined with `--emulator`.

[`android-emulator.yml`](../.github/workflows/android-emulator.yml) runs
all of this on the fixture with KVM, on every change to the stack and
**every week**, because the emulator and the system images change on
Google's side without a commit here. It keeps the screenshot as an
artifact. Projects that use the stack do the same in their `Container
image` workflow.

## Security and resources

- The emulator runs in the project's container, with the rest of the
  project's code: nothing crosses to the host or to the distrobox. Its
  `10.0.2.2` is the container's own `localhost`, not the host's.
- `/dev/kvm` is more kernel surface: give it only to the boxes that need
  it ([RULES.md](../RULES.md), section 13).
- The licences are accepted by you, in the bootstrap (in a terminal, or with
  `--accept-android-licenses` once you have read them). CI accepts them only
  for its throwaway containers.
- An emulator needs a few GB of memory on top of the build, and a few GB
  of disk in the home (system image and AVD). With several agent boxes on
  one laptop, keep one emulator running at a time.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `no usable /dev/kvm: the container must be created with KVM` | Recreate the box with `--kvm` (the home is kept); on the host, `/dev/kvm` must be readable and writable by your user |
| Bootstrap TODO `no /dev/kvm in this container` | The same; or `--skip-android-emulator` if this box does not need it |
| `the emulator is not installed in …` | Run `<project>-bootstrap` in a box created with `--kvm` |
| `several AVDs (…): name one, or set ANDROID_HEADLESS_AVD` | `android-headless start <avd>`, or export `ANDROID_HEADLESS_AVD` |
| `the emulator exited before Android booted` | Read the log it prints; `emulator -accel-check` tells whether KVM works; too little memory (`--memory`) or too few processes (`--pids`) also kill it |
| The emulator boots, then dies with `Segmentation fault` (exit 139) | The emulator's own tcmalloc recursing with NVIDIA's driver, in a box given an NVIDIA GPU. `android-headless` preloads glibc's allocator against it; if you start the emulator yourself, put `LD_PRELOAD=/lib/x86_64-linux-gnu/libc.so.6` in front ([details](android-dev-support.md#the-emulator-crashes-a-few-seconds-after-booting)). `ANDROID_EMULATOR_KEEP_TCMALLOC=1` turns the preload off |
| `Android did not boot within 600s` | A slow first boot: `android-headless start --timeout 1200` |
| Smoke test `libraries not found: …` | The image lacks a runtime package: add it to `install/android-emulator-runtime.sh` |
| `Running multiple emulators with the same AVD` | Another emulator uses the AVD: `android-headless stop`, or stop the other one. Stale locks are cleared by `start` when no emulator runs |
