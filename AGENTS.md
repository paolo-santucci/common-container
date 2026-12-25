# Instructions for coding agents

This repository holds the rules and the shared parts of the development
containers of every `paolo-santucci` project. [RULES.md](RULES.md) is the
normative text; this file is how to apply it. Read both before changing a
container, here or in a project.

## When you work on a project's container

The project has this repository as a submodule in `container/common`.

1. **Follow [RULES.md](RULES.md)**: names (section 2), layout (3), base image
   and user (4), required packages (5), image or bootstrap (6), and so on.
   Where a project deviates, its `CONTAINER.md` must say why.
2. **Never edit `container/common/`** in a project. A change that more than
   one project could use goes here first (see below), then the project
   updates its submodule. Project-only logic stays in the project's
   `container/` files, through the frameworks' hooks.
3. **Start from [templates/](templates)** for a new container or a missing
   file; replace every `@PLACEHOLDER@` and `TODO`.
4. **Use the frameworks**: `container/bootstrap.sh` and
   `container/smoke-test.sh` set the `CC_*` variables, define the hooks and
   call `cc_bootstrap_main` / `cc_smoke_main`. Do not re-implement git, GitHub
   CLI, checkout, safe.directory, option parsing or the summary.
5. **Required tools** (`git`, `gh`, `git-filter-repo`, `vim`, `rg`, `just`)
   come from `install/base-*.sh`; pass only the project's extra packages.
6. **Documentation in the same commit**: `CONTAINER.md` (sections of RULES.md
   section 12, template [templates/CONTAINER.md](templates/CONTAINER.md)) and
   the `README.md` container section. Add the snippet in
   [templates/AGENTS.container.md](templates/AGENTS.container.md) to the
   project's `AGENTS.md` once.
7. **Verify before you push**: `bash -n` and
   `shellcheck -x --source-path=container/common container/*.sh`, and parse
   every workflow you touched as YAML. The project's `Container image`
   workflow is the real test: report its result, and never claim a check you
   did not run.
8. Respect the project's own `AGENTS.md` (branches, status files, commit
   conventions): it wins over this file for anything about the project.

## When you work on this repository

- **Every change keeps the fixture green**: `.github/workflows/ci.yml` lints
  every script and runs the [fixture project](tests/README.md) on Ubuntu and
  Fedora. A new function, option or stack module gets a check in the
  fixture or in a stack's smoke test.
- **The frameworks are an interface**: functions and variables named in
  [README.md](README.md) and in the headers of `lib/*.sh` and
  `stacks/*/*.sh` are used by projects. Renaming or removing one breaks them
  at their next submodule update; say so in the pull request and list the
  projects to change.
- **Scripts**: Bash, `set -uo pipefail` in entry points, shellcheck clean
  (library files disable SC2317/SC2329 for functions called by others),
  quoted variables, `[[ ]]`. Library files only define functions and
  variables; they never run anything when sourced. `install/*.sh` run as root
  in image builds; `lib/` and `stacks/*/bootstrap.sh` run as the user and
  must never need root.
- **Idempotent**: every bootstrap step checks before it changes anything and
  can run any number of times.
- **Pinned downloads** are verified (checksum or signed repository).
- **Licences** are never accepted on the user's behalf. An `--accept-…`
  option is used only by the user or by CI inside a throwaway container.
- **No secrets**, no sudo for the development user, SELinux stays on
  (RULES.md section 13).
- **Container CI runs only when the container changes, weekly and on
  demand** (RULES.md section 11): push and pull-request paths cover
  `container/**`, `.dockerignore`, `.gitmodules`, the workflow and the
  toolchain pins the image installs from, never sources, scripts or
  seed-only manifests.
- **Rules change by pull request**, like code. When a rule changes, update
  RULES.md, the templates and AGENTS.md together.

## Android emulators

[`images/android-dev-support`](images/android-dev-support) is a distrobox
image for the windowed Android emulator and Android Studio
([guide](docs/android-dev-support.md)), for the user. The box is not a
sandbox: only trusted Google binaries run there. Never run project code in
it, and never start it with the host's network unless the user asks
(`--unshare-netns` is the default for a reason: the emulator's `10.0.2.2`
reaches the host's `localhost`).

Agents use the headless emulator of
[`stacks/android-emulator`](stacks/android-emulator) instead
([guide](docs/android-headless-emulator.md)): it runs inside the project's
container, with `/dev/kvm`. Its weekly workflow
(`.github/workflows/android-emulator.yml`) is how a broken emulator or
system image release shows up: keep it green.

## Git

- Work on a branch; never push to `main`.
- Commit messages: a short imperative summary line, then why.
