# android-dev-support: the Android emulator and Android Studio

`ghcr.io/paolo-santucci/android-dev-support` is a
[distrobox](https://distrobox.it/) image that runs the Android emulator and
Android Studio on your desktop, **with the GPU**. Every project that needs
an emulator uses this one box, so there is a single emulator to install and
keep up to date.

Why a distrobox and not the project's container: a rootless, SELinux-confined
container (airtight-box, plain Podman) exposes no DRM primary node and no X
server, so the emulator's renderer (which goes through GLX) cannot use the
GPU there. A distrobox shares the host's devices and display, so the
emulator gets its own window, the side panel and hardware rendering.

- [How it fits with the project containers](#how-it-fits-with-the-project-containers)
- [Create the box](#create-the-box)
- [What the image contains](#what-the-image-contains)
- [Bootstrap](#bootstrap)
- [Run the emulator](#run-the-emulator)
- [Install an app built in a project container](#install-an-app-built-in-a-project-container)
- [Android Studio](#android-studio)
- [Security](#security)
- [Smoke test](#smoke-test)
- [Update, rebuild, remove](#update-rebuild-remove)
- [Troubleshooting](#troubleshooting)

## How it fits with the project containers

```text
airtight-box <project>          android-dev-support (distrobox)
  builds the APK                  emulator, adb, Android Studio
  ~/airtight-home/<project>/...   ──── adb install ────▶  AVD
```

The project's container builds; the box only runs trusted Google binaries.
**Never run a project's scripts, Gradle or other build in the box**: a
distrobox is not a sandbox, and the project's files can be changed by
agents.

## Create the box

On the host (Fedora Silverblue and friends have distrobox):

```bash
images/android-dev-support/create-box.sh
```

The script, from a checkout of this repository, runs:

```bash
distrobox create --name android-dev-support \
    --image ghcr.io/paolo-santucci/android-dev-support:latest --pull \
    --home ~/.local/share/distrobox-homes/android-dev-support \
    --unshare-netns \
    --nvidia                      # only when nvidia-smi works on the host
distrobox enter android-dev-support -- android-dev-support-bootstrap
```

| Option | Why |
| --- | --- |
| `--home …/android-dev-support` | The SDK, the system images, the AVDs and Android Studio (10 GB or more) stay out of your real home |
| `--unshare-netns` | The box gets its own network. Inside the emulator, `10.0.2.2` is the `localhost` of whoever runs it: with the host's network, an app under test could reach every service listening on the host's `127.0.0.1`. Downloads and adb inside the box still work |
| `--nvidia` | Makes the host's NVIDIA driver available in the box, for `android-emulator --nvidia` |

`create-box.sh --help` lists its options (`--name`, `--image`, `--home`,
`--no-nvidia`, `--share-host-network`, and `-- BOOTSTRAP-OPTIONS`).

## What the image contains

| Component | Details |
| --- | --- |
| Base | toolbx's Ubuntu 24.04 image (what distrobox expects: sudo, locales, …) |
| Emulator runtime | Its libraries, Mesa (GL and Vulkan), and the X11/xcb libraries its bundled Qt needs: it has no Wayland plugin, so it runs through Xwayland |
| Java | OpenJDK 17 (JRE) for `sdkmanager` and `avdmanager` |
| Diagnostics | `glxinfo`, `vulkaninfo` |
| Tools | The common set: `git`, `gh`, `git-filter-repo`, `vim`, `ripgrep`, `just`, … |
| Commands | `android-dev-support-bootstrap`, `android-dev-support-smoke-test`, `android-emulator` |

**Not in the image**, because the Android SDK licence forbids
redistribution: the SDK, the emulator, the system images and Android
Studio. The bootstrap downloads them into the box's home after you accept
the licence. `/etc/profile.d/10-android-dev-support.sh` sets `ANDROID_HOME`
(`~/Android/Sdk` in the box's home), `JAVA_HOME` and `PATH`.

## Bootstrap

```bash
distrobox enter android-dev-support
android-dev-support-bootstrap                 # API 36, a phone AVD, Android Studio
android-dev-support-bootstrap --api 30        # also an API 30 image and AVD
```

| Step | What it does |
| --- | --- |
| Environment | Checks that it runs in a distrobox, not as root, and warns when the box shares your real home |
| Android SDK | Command-line tools, then the licences (shown in a terminal, or `--accept-android-licenses` once you have read them), then `platform-tools`, `emulator` and `system-images;android-<API>;google_apis;x86_64` for every `--api` |
| Virtual devices | One AVD per API level, `phone-api<API>`, on the `pixel_7` profile (`--device`) |
| Android Studio | The pinned release (checksum-verified, about 1.6 GB) into `~/.local/share/android-studio`, the `android-studio` command and a launcher exported to the host's application menu (`distrobox-export`) |
| Host | `/dev/kvm`, the OpenGL renderer the emulator will use, NVIDIA |
| Smoke test | `android-dev-support-smoke-test` |

```text
android-dev-support-bootstrap [options]
  --api LEVEL          system image and AVD for this API level (repeatable; default 36)
  --device PROFILE     avdmanager device profile for new AVDs (default pixel_7)
  --no-system-images   install neither system images nor AVDs
  --no-avd             install the system images, create no AVD
  --no-studio          do not install Android Studio
  --accept-android-licenses   accept the licences without showing them
  --skip-android-sdk   do not install or update the SDK
  --non-interactive / --interactive / --skip-smoke-test
```

Android Studio ships under the same Android SDK licence, so one acceptance
covers both. `STUDIO_VERSION`, `STUDIO_URL` and `STUDIO_SHA256` override the
pinned release; `ANDROID_CMDLINE_TOOLS_VERSION` the command-line tools.
Running the bootstrap again only adds what is missing.

## Run the emulator

```bash
android-emulator                    # the only AVD, or the list to choose from
android-emulator phone-api36        # a given AVD
android-emulator --nvidia           # render on the NVIDIA GPU (PRIME offload)
android-emulator phone-api36 -- -wipe-data
```

`android-emulator` adds `-gpu host` and `-no-metrics` to
`$ANDROID_HOME/emulator/emulator`, and preloads glibc's allocator (see
[The emulator crashes a few seconds after booting](#the-emulator-crashes-a-few-seconds-after-booting)).
The `android-studio` launcher preloads it too, so the emulators Android
Studio's Device Manager starts get it. If you run
`$ANDROID_HOME/emulator/emulator` yourself, add
`LD_PRELOAD=/lib/x86_64-linux-gnu/libc.so.6` in front.

### The emulator crashes a few seconds after booting

On a box created with `--nvidia`, the emulator boots (`Boot completed in
~15 s` in its log), then dies without an error of its own: run in a terminal,
it ends with `Segmentation fault (core dumped)`, exit code 139. This happens
even without `android-emulator --nvidia`, because the Vulkan loader still
loads NVIDIA's driver.

The cause is the emulator's own allocator, `libtcmalloc_minimal`. When a new
render thread starts, the dynamic loader allocates that thread's
thread-local storage through `realloc`, which goes to tcmalloc. tcmalloc
needs its per-thread cache, which lives in thread-local storage, so it calls
the loader again, and the two call each other until the stack overflows. The
loop needs a library with large dynamic TLS in the process, which NVIDIA's
GL/Vulkan driver is. The core dump shows it (on the host:
`coredumpctl info -1 --no-pager`): `tc_realloc`,
`tcmalloc::ThreadCache::CreateCacheIfNecessary()` and `ld-linux-x86-64.so.2`
repeating.

`android-emulator`, `android-studio` and `android-headless` start the
emulator with glibc's `libc.so.6` in `LD_PRELOAD`, so `malloc` and `realloc`
resolve to glibc's allocator instead of tcmalloc, and the loop cannot start.
tcmalloc is only a speed optimisation: expect no visible difference. With
the preload the emulator stays up on the NVIDIA GPU
(`Selecting Vulkan device: NVIDIA …` in its `-verbose` output).

- `ANDROID_EMULATOR_KEEP_TCMALLOC=1` turns the preload off, for instance to
  check whether a newer emulator has fixed tcmalloc.
- If NVIDIA still misbehaves, render on the integrated GPU by keeping the
  NVIDIA libraries out of the process (Intel shown; for AMD use
  `radeon_icd.json`):

  ```bash
  export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/intel_icd.json
  export VK_ICD_FILENAMES=$VK_DRIVER_FILES
  export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json
  export __GLX_VENDOR_LIBRARY_NAME=mesa
  android-emulator
  ```

## Install an app built in a project container

Build the APK in the project's container, then, in the box:

```bash
adb install -r /run/host$HOME_ON_HOST/airtight-home/<project>/<project>/<path-to>.apk
```

The box has its own home, so your real home is under `/run/host` (on
Silverblue `/run/host/var/home/<you>`). With airtight-box `--home-mode
shared` the project's home is `~/airtight-home/<project>` on the host. For a
Foglietto debug build, for example:

```bash
adb install -r /run/host/var/home/$USER/airtight-home/foglietto/foglietto/androidApp/build/outputs/apk/debug/*.apk
```

Agents do not drive this emulator. When they need to run the app (to take
screenshots or run instrumented tests), they use the **headless emulator
inside the project's container** ([guide](android-headless-emulator.md)),
so nothing has to connect the project's container to this box. Do not open
the box's adb or console ports to a project container instead.

## Android Studio

Start it from the host's application menu (**Android Studio**) or with
`android-studio` in the box. It finds the SDK in `~/Android/Sdk` and the
AVDs the bootstrap created. Open projects from your real home through
`/run/host/…`; remember that a Gradle build started by Studio runs the
project's code in the box (see [Security](#security)): build trusted
projects only, or build in the project's container.

## Security

- **The box is not a sandbox.** It runs as you, sees the host's devices and,
  through `/run/host`, your files. That is acceptable because only trusted
  Google binaries run in it.
- **No project code in the box**: no `./gradlew`, no `tool/*.sh`, no
  scripts from `~/airtight-home`. Agents can change those files.
- **Apps under test** run inside the emulator's virtual machine (KVM). With
  `--unshare-netns` they cannot reach the services on the host's
  `127.0.0.1`; they can still reach your network and the internet.
- **adb** stays inside the box unless you deliberately open it (above).

## Smoke test

`android-dev-support-smoke-test` checks the common tools, then the SDK and
its licence, the emulator (`-version`), that the emulator's Qt `xcb` plugin
finds every library it links against (the cause of "could not load the Qt
platform plugin xcb"), the AVDs, KVM (`emulator -accel-check`), that OpenGL
renders on a GPU and not on `llvmpipe`, and Android Studio. What the
bootstrap installs is a warning until it is there. `--skip-android` leaves
out the SDK, the emulator and the AVDs, for a box bootstrapped with
`--skip-android-sdk`.

## Update, rebuild, remove

- **New image** (weekly rebuild, library fixes): `distrobox upgrade` does not
  change the image; recreate the box with the same home:
  `distrobox rm android-dev-support && images/android-dev-support/create-box.sh`.
  The SDK, the AVDs and Android Studio are kept in the home.
- **Build the image locally:**
  `podman build -f images/android-dev-support/Containerfile -t android-dev-support .`
  from the repository root, then `create-box.sh --image localhost/android-dev-support`.
- **Remove everything:** `distrobox rm android-dev-support` and delete
  `~/.local/share/distrobox-homes/android-dev-support`.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `Could not load the Qt platform plugin "xcb"` | A library is missing: `android-dev-support-smoke-test` names it (check "the Qt xcb plugin finds all its libraries"); add the package to the Containerfile |
| The emulator boots, then dies: `Segmentation fault (core dumped)`, exit 139 | The emulator's tcmalloc with NVIDIA's driver: start it with `android-emulator` or `android-studio`, which preload glibc's allocator ([details](#the-emulator-crashes-a-few-seconds-after-booting)) |
| `adb devices` shows `unauthorized` | A Google Play system image asks before allowing debugging: accept **Allow USB debugging?** on the emulator's screen (tick **Always allow from this computer**). The key is `~/.android/adbkey` in the box. The AVDs the bootstrap creates use `google_apis` images, which do not ask |
| `OpenGL renders on the CPU (llvmpipe)` | The box does not see the GPU driver: for NVIDIA recreate the box with `--nvidia`; for Intel/AMD check `/dev/dri` in the box |
| `GlxEngine… Failed to open display` | No `DISPLAY` in this shell: start from a terminal of your graphical session |
| `/dev/kvm is missing` / not usable | Enable virtualisation in the firmware; on the host, `ls -l /dev/kvm` must allow your user |
| `Could not load devices from …/devices.xml` (avdmanager) | Harmless: the AVD is created anyway |
| The SDK landed in your real home | The box was created without `--home`: recreate it with `create-box.sh` |
