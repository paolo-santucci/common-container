# Rules for development containers

These rules apply to every project of `paolo-santucci` that has a
development container. They are normative: **must** and **never** are
requirements, **should** is the default unless the project documents why it
deviates. [AGENTS.md](AGENTS.md) turns them into instructions for coding
agents; [templates/](templates/) has a starting point for every file named
here.

- [1. Principles](#1-principles)
- [2. Names](#2-names)
- [3. Repository layout](#3-repository-layout)
- [4. Base image and user](#4-base-image-and-user)
- [5. Required packages](#5-required-packages)
- [6. Image or bootstrap?](#6-image-or-bootstrap)
- [7. Containerfile](#7-containerfile)
- [8. Bootstrap](#8-bootstrap)
- [9. Smoke tests](#9-smoke-tests)
- [10. Environment profile](#10-environment-profile)
- [11. Continuous integration](#11-continuous-integration)
- [12. Documentation](#12-documentation)
- [13. Security](#13-security)
- [14. Android emulator](#14-android-emulator)
- [15. Using common-container](#15-using-common-container)

## 1. Principles

1. **One image per project** carries everything the project needs that may
   be redistributed: toolchains, libraries, tools, caches. A new developer
   or agent pulls it, runs the bootstrap and works.
2. **What cannot be in an image is installed by the bootstrap**: anything
   personal (identity, logins), anything that needs the user's consent
   (licences that forbid redistribution) and anything that belongs to one
   checkout.
3. **Isolation first.** Images run under rootless Podman and
   [airtight-box](https://github.com/paolo-santucci/airtight-box), with
   SELinux enforcing, as a user without sudo. Docker works too, but it is not
   the reference.
4. **No editor coupling.** No VS Code `devcontainer.json`, no IDE-specific
   configuration. A terminal is enough.
5. **The same layout, names and commands in every project**, so a person or
   an agent who knows one container knows them all.
6. **Common parts live here** and reach the projects through a submodule
   ([section 15](#15-using-common-container)). A fix is made once.
7. **Every claim is tested.** The smoke tests exercise what the
   documentation promises, and CI runs them before an image is published.

## 2. Names

| What | Name |
| --- | --- |
| Project | The repository name, lowercase (`foglietto`, `metra`) |
| Image | `ghcr.io/paolo-santucci/<project>`, **no suffix** (`-dev`, `-devcontainer`) |
| Container (airtight-box box, `podman --name`) | `<project>` |
| Home volume (plain Podman) | `<project>-home` |
| Bootstrap command | `<project>-bootstrap` |
| Smoke-test command | `<project>-smoke-test` |
| Environment profile | `/etc/profile.d/10-<project>.sh` |
| Workflow | `.github/workflows/container.yml`, named `Container image` |
| Guide | `CONTAINER.md` at the repository root |

Images that serve several projects are named after their purpose, never
after one project: `android-dev-support`, published from this repository.

## 3. Repository layout

```text
<project>/
├── container/
│   ├── Containerfile        the image
│   ├── bootstrap.sh         installed as <project>-bootstrap
│   ├── smoke-test.sh        installed as <project>-smoke-test
│   ├── profile.sh           installed as /etc/profile.d/10-<project>.sh
│   └── common/              this repository, as a git submodule
├── .dockerignore            allowlist: only what the image needs
├── .github/
│   ├── workflows/container.yml
│   └── dependabot.yml       keeps container/common up to date
├── CONTAINER.md             the guide (section 12)
└── README.md                links CONTAINER.md
```

Project files that only exist for the container go in `container/`. Never
edit `container/common/` in a project: change this repository and update
the submodule.

## 4. Base image and user

- **Base**: `docker.io/library/ubuntu:24.04` unless the project targets
  another distribution (Shard targets Fedora: `docker.io/library/fedora:44`).
  Always the fully qualified name: Podman does not guess registries.
- **Architecture**: `linux/amd64`. Others only when every toolchain ships
  for them and CI tests them.
- **User**: `dev`, uid and gid 1000, created by
  [`install/user.sh`](install/user.sh). Ubuntu's `ubuntu` user is removed.
  `podman --userns=keep-id:uid=1000,gid=1000` and airtight-box map the host
  user onto it.
- **No sudo**, ever, for the development user. Root work goes through the
  host: `podman exec --user root`, `airtight-box --root-run`.
- `WORKDIR /workspace`, `CMD ["bash", "-l"]`.
- Toolchains live in `/opt/<tool>`, created for `dev` by `install/user.sh
  --dir`, so they survive a persistent home and the layers that fill them are
  written by `dev` (a `chown` would copy every file).

## 5. Required packages

Every image must have these commands, installed by
[`install/base-ubuntu.sh`](install/base-ubuntu.sh) or
[`install/base-fedora.sh`](install/base-fedora.sh), never listed by hand:

| Command | Package (Ubuntu / Fedora) |
| --- | --- |
| `vim` | `vim` / `vim-enhanced` |
| `gh` | `gh` from GitHub's apt repository / Fedora's `gh` |
| `git` | `git` |
| `git filter-repo` | `git-filter-repo` |
| `rg` | `ripgrep` |
| `just` | `just` |

The same scripts add a base set (`bash-completion`, `ca-certificates`,
`curl`, `file`, `jq`, `less`, `openssh-client(s)`, `procps`, `python3`,
`shellcheck`, `unzip`, `xz`, `zip`, ...) and the project's own packages,
given as arguments. The smoke tests exercise every required command.

## 6. Image or bootstrap?

| Kind of thing | Where | Example |
| --- | --- | --- |
| Toolchain that may be redistributed | Image, pinned and checksum-verified, in `/opt` | Flutter, Rust, Node.js, JDK, Typst |
| System libraries and tools | Image (distribution packages) | GTK, WebKitGTK, SQLite, Wine |
| Software whose licence needs the user's acceptance or forbids redistribution | Bootstrap, **after explicit acceptance**, into the user's home | Android SDK, Microsoft SDK/CRT (cargo-xwin), Android Studio |
| Personal data and secrets | Bootstrap, interactively or from the environment | git identity, `gh auth login`, tokens |
| Settings a tool keeps in the home | Bootstrap (the image's copy does not reach a persistent home) | `flutter config` |
| Per-checkout state | Bootstrap | dependencies, code generation, git hooks, local config files |
| Download caches | Image, as a **seed** in `/opt/<name>-seed`, copied into the home by the bootstrap | pub cache, crates, npm cache, Gradle distribution |
| Release signing material | **Never** in a container | keystores, store credentials |

Seeds exist because the home is persistent (airtight-box, a named volume)
and an image layer is not: the bootstrap copies what the home lacks
(`cc_seed_step`) and never overwrites.

## 7. Containerfile

- **Header comment**: what the image is, where it is published, what it
  contains, what it deliberately does not contain and why, the build
  command. Every non-obvious layer gets a comment saying why.
- **Layer order**, from the least to the most frequently changed:
  1. system packages (`install/base-*.sh` plus the project's)
  2. the user and the `/opt` directories (`install/user.sh`)
  3. the environment profile (`install/profile.sh`)
  4. toolchains, installed **as `dev`** (`USER dev`), with the stack
     installers copied individually
  5. seeds
  6. the common library and the project's scripts, **last**: editing a
     script never rebuilds a toolchain
- **Pins**: every downloaded artefact has a version `ARG` and, when the
  publisher provides one, a checksum `ARG`, verified with `sha256sum -c`.
  When a project floats a version on purpose (Node.js `22`, Rust `stable`),
  the header says so and the weekly rebuild keeps it current.
- **Build context** is the repository root; `.dockerignore` is an
  allowlist (`*` or `**`, then `!` entries) so sources, `.git`, build output
  and secrets never reach the builder. Manifests needed for a seed are
  copied one by one or bind-mounted (`RUN --mount=type=bind`).
- **Labels**: `org.opencontainers.image.title`, `.description`, `.source`,
  `.licenses`.
- **Never** secrets in `ARG`, `ENV` or a layer, **never** `sudo`, **never**
  a `chown -R` of a toolchain.

## 8. Bootstrap

`<project>-bootstrap` is `container/bootstrap.sh` on top of
[`lib/bootstrap.sh`](lib/bootstrap.sh). It must:

- **never need root**, and refuse to be treated as if it did;
- be **idempotent**: every step checks before it changes anything, so it
  can run any number of times, for example after a pull or a checkout
  change;
- **prompt only in a terminal**, and turn every step that needs input into
  a TODO in non-interactive runs;
- **accept a licence only explicitly**: in a terminal by showing it, or with
  an `--accept-<what>-licen[cs]es` flag whose help gives the licence URL;
- end with a **summary** (TODOs, errors) and exit 1 if anything failed;
- run the smoke test at the end (skippable).

Common options, provided by the framework:

| Option | Effect |
| --- | --- |
| `--non-interactive` / `--interactive` | never / always prompt (default: when stdin is a terminal) |
| `--repo DIR` | the checkout (default: git top level of the current directory, `/workspace`, `~/<project>`) |
| `--clone[=DIR]` | clone the repository (default `~/<project>`) when no checkout is found; the development branch when it is not the default |
| `--skip-project-setup` | skip the project's own steps |
| `--skip-smoke-test` | do not run the smoke test |
| `--smoke-level LEVEL` | `image`, `project` or `full` |

Common steps, in order: environment, git identity (plus
`init.defaultBranch=main` and `core.editor=vim` when unset), GitHub CLI
(`GH_TOKEN`/`GITHUB_TOKEN`, or `gh auth login` and `gh auth setup-git`),
checkout, `safe.directory` (only when git refuses the checkout), the
project's steps, the smoke test, the summary. Project options and stack
modules add options through `CC_OPTION_HANDLERS`.

## 9. Smoke tests

`<project>-smoke-test` is `container/smoke-test.sh` on top of
[`lib/smoke.sh`](lib/smoke.sh). It must run **every** check and report all
problems at once; warnings never fail the run; exit status 0 when every
check passed.

| Level | Must check |
| --- | --- |
| *(default)* image | Non-root user, writable home, image environment, UTF-8. Every required command found **and exercised** (a commit, a history rewrite, a search, a headless edit, a `just` recipe). Each toolchain at its pin and able to build something small offline. Seeds present. Per-user things the bootstrap installs (an SDK, the copied seeds): **warnings**. Host integration (display, GPU render node, session bus, KVM when relevant): **warnings** when missing, **failures** when present but broken. No checkout, no network |
| `--project` | Also: the per-user things are **required**; the checkout is found, readable by git and writable; its pins match the image; dependencies resolve; a real build and the fast tests pass |
| `--full` | Also what the project's CI runs (format, lint, the whole test suite, release builds) |

A project may add flags for expensive optional checks;
[stacks/android-emulator](stacks/android-emulator) adds `--emulator`,
which boots the headless emulator ([section 14](#14-android-emulator)).

A container can live without the Android SDK, for instance because its
licences were not accepted. [stacks/android-sdk](stacks/android-sdk) adds
`--skip-android` for it, at any level: the SDK and the emulator are not
checked. A project's own checks that need the SDK (an APK build, `NDK_HOME`)
must honour it through `CC_SKIP_ANDROID` and report `SKIP`; everything else,
including what the image ships for Android, is still checked.

## 10. Environment profile

`container/profile.sh` is installed as `/etc/profile.d/10-<project>.sh` by
[`install/profile.sh`](install/profile.sh), which also hooks it into
`/etc/bash.bashrc` on Ubuntu. The image sets the same variables with `ENV`,
but `su -`, SSH and some terminal integrations start without them. The
profile must be POSIX `sh`, **never override** a value that is already
set, and set variables that depend on `$HOME` (an SDK in the home), which
`ENV` cannot.

## 11. Continuous integration

`.github/workflows/container.yml` (template:
[templates/container.yml](templates/container.yml)) must:

- run **only when the container changes, weekly and on demand**, never
  because the application changed: pushes to the default branch (and to the
  development branch when work happens elsewhere) and pull requests are
  filtered on the paths that define the image; a weekly `schedule` picks up
  security updates and floating toolchains; `workflow_dispatch` covers the
  rest. The paths are:
  - `container/**` (the `container/common` submodule included),
    `.dockerignore`, `.gitmodules` and the workflow itself;
  - the **toolchain pins** the Containerfile installs from, because a change
    there is a different image: `rust-toolchain.toml`, `.flutter-version`,
    `gradle/wrapper/gradle-wrapper.properties`, and similar;
  - never the project's sources, scripts outside `container/`, or the
    manifests and lockfiles the image copies only to fill a seed
    (`Cargo.lock`, `pubspec.lock`, `package.json`, ...): a seed that lags
    behind is refreshed by the weekly run, the bootstrap and the package
    manager, and the project's own CI tests the code;
- check out **with submodules**;
- lint `container/*.sh` with shellcheck;
- build once with Buildx (GitHub Actions cache, scope `container`) and test
  that exact image: the image smoke test, then the bootstrap and the
  `--project` smoke test against the checkout handed to uid 1000; the full
  level on demand (`full_check`), or always when manual runs are not
  possible on the development branch;
- **publish only if every step passed**, only from the default or
  development branch, never from a pull request, with the tags `latest`,
  `sha-<commit>` and, for scheduled runs, `YYYYMMDD`;
- pin third-party actions to full commit SHAs;
- accept licences (`--accept-…`) only inside throwaway test containers,
  never for the published image.

Validate the YAML (for example with `python3 -c 'import yaml, sys;
yaml.safe_load(open(sys.argv[1]))'`) before pushing: a syntax error makes
GitHub report a run with no jobs.

## 12. Documentation

Every project has `CONTAINER.md` at the root, linked from `README.md`
(template: [templates/CONTAINER.md](templates/CONTAINER.md); reference:
Foglietto's). It is written in English, in plain sentences, with commands
that work as written. Sections, in this order:

1. **Introduction**: what the image is for, what it contains in one
   sentence, what the bootstrap adds, the image name and the Containerfile
   link, what it is not for.
2. **Contents** (a linked list of the sections).
3. **What is in the image**: a table (component, details), then the
   environment variables and the profile.
4. **Get the image**: `podman pull`, the tags, registry login when the
   package is private.
5. **Use it with airtight-box** (recommended for agents): the create
   command, the first steps, then notes on home, GUI, devices, resources,
   root work and updates.
6. **Use it with Podman**: a long-running container and a one-off shell,
   with a table explaining every option (`--userns=keep-id`, `:Z`, the home
   volume, devices, limits).
7. **Use it with Docker**: the differences only.
8. **Bootstrap**: a table of steps, the options block, environment
   overrides.
9. **Smoke tests**: a table of levels and examples.
10. Project-specific sections (daily work, devices, GUI, packaging, ...).
11. **Build the image locally**: the command and a table of build
    arguments.
12. **How CI builds and publishes the image**: a table of triggers, what
    each run checks.
13. **What the image does not contain**, and why.
14. **Troubleshooting**: a table of symptom and fix, with the exact
    messages the scripts print.
15. **Changes from the previous setup**, while one exists.

The `README.md` section is short: what the image has, a `podman run`
example with the bootstrap, and the link. When the container changes,
`CONTAINER.md` changes in the same commit.

## 13. Security

- **No sudo** for the development user; **no privileged containers**.
- **SELinux stays on**: mount checkouts with `:Z` (or `:z` when shared on
  purpose), never `--security-opt label=disable`, never relabel a home.
- **No secrets** in images, build arguments, layers, logs or the
  repository. Tokens come from the environment or `gh auth login`.
- **Licences** are accepted by the user, never by an image build; CI may
  accept them only for its throwaway containers.
- **Devices** (`/dev/kvm`, GPUs, the display) are passed only to the
  containers that need them, and the smoke tests report them.
- **Code from a checkout runs only inside the project's container.** Never
  run a project's scripts or builds in a distrobox or on the host: agents
  can modify them.
- Untrusted downloads are verified (checksums, signed repositories).

## 14. Android emulator

There are two emulators, for two jobs. Neither is in an image: the
Android SDK licence forbids it, so the bootstrap installs the emulator and
its system image into the home after the licences are accepted.

- **For you, with a window and the GPU:** the emulator and Android Studio
  run in the **`android-dev-support`** distrobox
  ([docs/android-dev-support.md](docs/android-dev-support.md)), created
  with its own home and its own network namespace. A rootless,
  SELinux-confined container exposes no DRM primary node and no X server,
  so a windowed emulator there falls back to slow software rendering. The
  project's container builds the APK and `adb install` from the box
  installs it. Only trusted Google binaries run in the box, never project
  code (section 13).
- **For agents, without a window:** a project whose agents need to run the
  app (screenshots, instrumented tests) uses
  [stacks/android-emulator](stacks/android-emulator)
  ([docs/android-headless-emulator.md](docs/android-headless-emulator.md)).
  The emulator runs in the project's own container, created with
  `/dev/kvm` (airtight-box `--kvm`), with software rendering, and is
  driven with `android-headless start | screenshot | stop`. Its smoke test
  must offer `--emulator` (a real boot and a screenshot), and the
  project's CI must run it with KVM, including the weekly run.

The Android SDK needed to **build** (platforms, build-tools, NDK) is
installed in the project's container by the bootstrap
([stacks/android-sdk](stacks/android-sdk)).

## 15. Using common-container

The projects include this repository as a submodule:

```bash
git submodule add https://github.com/paolo-santucci/common-container container/common
```

- The Containerfile copies what it needs from `container/common/`:
  `install/` (base packages, user, profile), the stack installers it uses,
  and finally `lib/` and `stacks/` into `/usr/local/lib/common-container`.
- `container/bootstrap.sh` and `container/smoke-test.sh` source the
  frameworks and the stack modules from there.
- `.github/dependabot.yml` (template:
  [templates/dependabot.yml](templates/dependabot.yml)) opens a pull request
  when this repository changes; its CI proves the project still works.
- To change something common: change it here (with a test in `tests/`),
  merge, then let Dependabot update the projects, or run `git submodule
  update --remote container/common`.

Changes to these rules follow the same path: a pull request here, then
each project adopts it.
