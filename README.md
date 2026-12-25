# common-container

What the development containers of `paolo-santucci`'s projects share:

- **[RULES.md](RULES.md)**: how a project's container is built, named,
  bootstrapped, tested and documented. [AGENTS.md](AGENTS.md) turns them
  into instructions for coding agents.
- **The common parts**, which projects include as a git submodule at
  `container/common`, so a fix is made once:
  - [`install/`](install): base packages (with the required tools `git`,
    `gh`, `git-filter-repo`, `vim`, `ripgrep`, `just`), the `dev` user, the
    environment profile;
  - [`lib/`](lib): the bootstrap and smoke-test frameworks behind every
    `<project>-bootstrap` and `<project>-smoke-test`;
  - [`stacks/`](stacks): what projects on the same technology share
    (Android SDK, Flutter, Rust, Node.js, Gradle).
- **[templates/](templates)**: a starting point for every file of a
  project's container, its guide and its CI.
- **Images useful to several projects**: [`android-dev-support`](docs/android-dev-support.md),
  a distrobox with the Android emulator and Android Studio.
- **A headless Android emulator for agents**, inside the project's
  container: [`stacks/android-emulator`](docs/android-headless-emulator.md).

## Use it in a project

```bash
git submodule add https://github.com/paolo-santucci/common-container container/common
```

Then copy the templates ([templates/README.md](templates/README.md) says
how) and follow [RULES.md](RULES.md). In short, a project's
`container/bootstrap.sh` is a few lines of configuration and hooks on top of
the framework:

```bash
CC_PROJECT=foglietto
CC_REPO_URL=https://github.com/paolo-santucci/foglietto.git
CC_ROOT="${CC_ROOT:-/usr/local/lib/common-container}"
cc_is_checkout() { [[ -f "$1/settings.gradle.kts" && -d "$1/shared" ]]; }

. "$CC_ROOT/lib/bootstrap.sh"
. "$CC_ROOT/stacks/android-sdk/bootstrap.sh"
CC_ANDROID_PACKAGES=("platforms;android-36" "build-tools;36.0.0")

cc_project_steps() { cc_android_sdk_step; }
cc_bootstrap_main "$@"
```

and gets the common options (`--clone`, `--repo`, `--non-interactive`,
`--smoke-level`, ...), the git and GitHub CLI set-up, the checkout handling,
the smoke test and the summary.

## Layout

```text
RULES.md                    the rules
AGENTS.md                   instructions for agents
install/                    run by Containerfiles as root
  base-ubuntu.sh            required + base packages (+ the project's)
  base-fedora.sh            the same for Fedora
  user.sh                   the dev user (uid 1000, no sudo), /opt dirs
  profile.sh                /etc/profile.d/10-<project>.sh
lib/                        sourced by the project's scripts
  common.sh                 shared helpers
  bootstrap.sh              the bootstrap framework
  smoke.sh                  the smoke-test framework
stacks/<stack>/             install.sh (image), bootstrap.sh, smoke.sh
                            (android-emulator: also the android-headless command)
templates/                  files to copy into a project
images/android-dev-support/ the Android emulator distrobox
docs/                       guides
tests/                      a fixture project and the images CI tests it in
```

## The frameworks

A project script sets a few variables, defines hooks, sources the framework
and calls its main function.

| | Bootstrap (`lib/bootstrap.sh`) | Smoke test (`lib/smoke.sh`) |
| --- | --- | --- |
| Required | `CC_PROJECT`, `CC_REPO_URL`, `cc_is_checkout DIR` | `CC_PROJECT`, `cc_is_checkout DIR` |
| Optional | `CC_REPO_BRANCH`, `cc_project_steps`, `CC_OPTION_HANDLERS` / `CC_USAGE_HANDLERS` for extra options | `CC_ENV_VARS`, `CC_EXTRA_TOOLS`, `cc_smoke_image`, `cc_smoke_project`, `CC_SMOKE_OPTION_HANDLERS` |
| Helpers | `cc_step`, `cc_info`, `cc_todo`, `cc_error`, `cc_ask`, `cc_seed_step` | `cc_section`, `cc_check`, `cc_ok`, `cc_warn`, `cc_skip`, `cc_bad`, `cc_missing`, `cc_level_at_least`, `cc_seed_smoke` |
| Entry point | `cc_bootstrap_main "$@"` | `cc_smoke_main "$@"` |

Stack modules add steps and checks: `cc_android_sdk_step`,
`cc_android_emulator_step`, `cc_flutter_settings_step`, `cc_pub_seed_step`,
`cc_rust_toolchain_step`, `cc_cargo_seed_step`, `cc_gradle_seed_step`;
`cc_android_sdk_smoke`, `cc_android_emulator_smoke`, `cc_flutter_smoke`,
`cc_rust_smoke`, `cc_node_smoke`, `cc_gradle_smoke`. Each file documents its
functions in its header. `stacks/android-sdk/smoke.sh` also adds
`--skip-android` to the smoke test and sets `CC_SKIP_ANDROID` for the
project's own checks.

## Changing this repository

Every change is a pull request with green CI:

- **CI** (`.github/workflows/ci.yml`) runs `bash -n` and shellcheck on every
  script and parses the YAML, then builds the [fixture](tests/README.md)
  project on Ubuntu and Fedora and runs its bootstrap (twice) and smoke
  tests.
- **android-dev-support image** builds, tests and publishes
  `ghcr.io/paolo-santucci/android-dev-support`.
- **Android headless emulator** (`.github/workflows/android-emulator.yml`)
  builds the [Android fixture](tests/README.md), installs the emulator with
  KVM, boots it and takes a screenshot; also weekly.

Projects pick changes up when Dependabot updates their submodule; their own
CI then proves they still work. A change that breaks the frameworks' interface
(a renamed function or variable) needs a note in the pull request and a
change in every project.

## Licence

[AGPL-3.0](LICENSE). Projects that include this repository as a submodule
keep their own licence for their own files.
