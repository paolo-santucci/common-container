# Development container

<!-- Template from paolo-santucci/common-container (templates/CONTAINER.md).
     Replace @PROJECT@ / @TITLE@, fill in every TODO, delete what does not
     apply, keep the order of the sections (RULES.md, section 12). -->

One image has everything needed to develop and test @TITLE@ on Linux: TODO
(the toolchains and tools, in one sentence). TODO (what cannot ship in an
image, and why) is installed into your home by a bootstrap script, which
also sets up your personal state (git identity, GitHub login, caches). None
of that is in the image.

The image is published as **`ghcr.io/paolo-santucci/@PROJECT@`** and built
from [`container/Containerfile`](container/Containerfile), following the
[common container rules](container/common/RULES.md). TODO (what the image is
not for, e.g. iOS builds, release signing).

- [What is in the image](#what-is-in-the-image)
- [Get the image](#get-the-image)
- [Use it with airtight-box](#use-it-with-airtight-box) (recommended for agents)
- [Use it with Podman](#use-it-with-podman)
- [Use it with Docker](#use-it-with-docker)
- [Bootstrap](#bootstrap)
- [Smoke tests](#smoke-tests)
- [Build the image locally](#build-the-image-locally)
- [How CI builds and publishes the image](#how-ci-builds-and-publishes-the-image)
- [What the image does not contain](#what-the-image-does-not-contain)
- [Troubleshooting](#troubleshooting)

## What is in the image

| Component | Details |
| --- | --- |
| Base | Ubuntu 24.04, `linux/amd64` |
| TODO toolchain | Version, pin, where it lives (`/opt/...`) |
| Tools | `git`, `git-filter-repo`, `gh`, `vim`, `ripgrep` (`rg`), `just`, `shellcheck`, `jq`, `python3`, `curl`, `zip`/`unzip`, `openssh-client`, `bash-completion` |
| Seeds | TODO: the caches the bootstrap copies into your home |
| User | `dev`, uid/gid 1000, **no sudo** |
| Helpers | `@PROJECT@-bootstrap`, `@PROJECT@-smoke-test` |

Environment: TODO (variables set with `ENV`). Shells that do not inherit the
image environment (`su -`, SSH, some terminal integrations) get the same
values from `/etc/profile.d/10-@PROJECT@.sh`.

## Get the image

```bash
podman pull ghcr.io/paolo-santucci/@PROJECT@:latest
```

Tags: `latest` (default branch), `sha-<commit>` (every published build) and
`YYYYMMDD` (weekly rebuild). TODO, private packages only: log in with a
`read:packages` token first (`podman login ghcr.io`).

## Use it with airtight-box

[airtight-box](https://github.com/paolo-santucci/airtight-box) runs the image
as a persistent rootless Podman container with its own home, no access to
your real home, and SELinux enforcing. It is the recommended way to let
coding agents work on @TITLE@.

```bash
airtight-box @PROJECT@ --image ghcr.io/paolo-santucci/@PROJECT@:latest \
    --home-mode shared --gui none \
    --pids 4096 --memory 8g

airtight-box --enter @PROJECT@
@PROJECT@-bootstrap --clone       # clones into ~/@PROJECT@, then sets everything up
cd ~/@PROJECT@
just --list                       # TODO: the first useful command
```

- **Home:** `/home/@PROJECT@` inside the container, `~/airtight-home/@PROJECT@`
  on the host. With `--home-mode shared` you can open the checkout from the
  host as your own files.
- **GUI / devices:** TODO (`--gui wayland`, `--gpu`, `--kvm` only if needed).
- **Root:** there is no sudo. Run administrative commands from the host with
  `airtight-box --root-run @PROJECT@ COMMAND`.
- **Updating the image:** pull the new image, remove the container and create
  it again with the same command. The home is kept; run `@PROJECT@-bootstrap`
  again, it only changes what is missing.

## Use it with Podman

Rootless Podman, with your checkout on the host mounted into the container:

```bash
cd ~/src/@PROJECT@                     # your checkout on the host
podman run -d --name @PROJECT@ \
    --userns=keep-id:uid=1000,gid=1000 \
    -v "$PWD":/workspace:Z \
    -v @PROJECT@-home:/home/dev \
    --memory 8g --pids-limit 4096 \
    ghcr.io/paolo-santucci/@PROJECT@:latest sleep infinity

podman exec -it @PROJECT@ bash -l
@PROJECT@-bootstrap
```

| Option | Why |
| --- | --- |
| `--userns=keep-id:uid=1000,gid=1000` | Maps your host user onto `dev`, whatever your host uid, so the checkout is writable and new files belong to you |
| `-v "$PWD":/workspace:Z` | The checkout. `:Z` gives it a private SELinux label for this container, so SELinux stays on (never `--security-opt label=disable`). Only on your own project directories, never on your home |
| `-v @PROJECT@-home:/home/dev` | A named volume for the home: caches, git configuration and GitHub login survive a new container |
| `--memory`, `--pids-limit` | Room for builds; the pids limit counts threads |

For a one-off shell:

```bash
podman run -it --rm --userns=keep-id:uid=1000,gid=1000 \
    -v "$PWD":/workspace:Z -v @PROJECT@-home:/home/dev \
    ghcr.io/paolo-santucci/@PROJECT@:latest
```

Root commands: `podman exec --user root @PROJECT@ apt-get install -y
PACKAGE`; they last as long as that container: add lasting packages to the
Containerfile.

## Use it with Docker

```bash
docker run -it --rm -v "$PWD":/workspace -v @PROJECT@-home:/home/dev \
    ghcr.io/paolo-santucci/@PROJECT@:latest
```

The development user is uid 1000: the checkout must be writable by uid 1000
(or pass `--user "$(id -u):$(id -g)"`).

## Bootstrap

`@PROJECT@-bootstrap` sets up what an image cannot carry. It never needs root
and every step checks before it changes anything, so you can run it again at
any time.

| Step | What it does |
| --- | --- |
| git identity | Asks for `user.name` and `user.email` if they are missing; sets `init.defaultBranch=main` and `core.editor=vim` only when unset |
| GitHub CLI | Uses `GH_TOKEN`/`GITHUB_TOKEN` if set, otherwise runs `gh auth login` and `gh auth setup-git` |
| Checkout | Finds the checkout (current directory, `/workspace`, `~/@PROJECT@`) or clones it with `--clone[=DIR]` |
| safe.directory | Marks the checkout safe only if git refuses it (owned by another uid) |
| TODO | The project's steps |
| Smoke test | Runs `@PROJECT@-smoke-test` at the level you choose |

```text
@PROJECT@-bootstrap [options]
  --non-interactive    never prompt; steps that need input are reported instead
  --interactive        prompt even when stdin does not look like a terminal
  --repo DIR           the checkout
  --clone[=DIR]        clone the repository into DIR (default ~/@PROJECT@)
  --skip-project-setup skip the project's own steps
  --skip-smoke-test    do not run the smoke test at the end
  --smoke-level LEVEL  image | project | full  (default: image)
  TODO                 the project's options
```

It ends with a summary of what is still to do by hand and exits with status 1
if anything failed.

## Smoke tests

`@PROJECT@-smoke-test` checks that the environment is healthy. It runs every
check and reports all problems at once; warnings do not fail the run.

| Level | Checks |
| --- | --- |
| *(default)* image | Non-root user, writable home, image environment, UTF-8 locale. `git`, `gh`, `git-filter-repo`, `vim`, `rg`, `just`, each one found and exercised. TODO: toolchains, seeds, per-user things (warnings). Host: display, GPU render node, session bus (warnings) |
| `--project` | Also: the checkout is readable and writable, TODO (pins, dependencies, a build) |
| `--full` | Also: TODO (what CI runs) |

```bash
@PROJECT@-smoke-test              # the image, offline
@PROJECT@-smoke-test --project    # plus the checkout and a build
@PROJECT@-smoke-test --full       # plus what CI runs
```

TODO, with the Android SDK only: `--skip-android`, with any level, leaves out
what needs the SDK (list the project's own checks), for a container
bootstrapped with `--skip-android-sdk`.

## Build the image locally

The build context is the repository root, and the common files come from the
`container/common` submodule:

```bash
git submodule update --init
podman build -f container/Containerfile -t @PROJECT@ .
```

Then use `localhost/@PROJECT@` instead of `ghcr.io/paolo-santucci/@PROJECT@:latest`.

| Argument | Default |
| --- | --- |
| TODO | TODO |

## How CI builds and publishes the image

`.github/workflows/container.yml`:

| Trigger | Builds and tests | Publishes |
| --- | --- | --- |
| Push to `main` touching `container/**`, `.dockerignore`, `.gitmodules`, the workflow, TODO | yes | `latest`, `sha-<commit>` |
| Pull request to `main` touching the same paths | yes | no |
| Weekly schedule | yes | `latest`, `sha-<commit>`, `YYYYMMDD` |
| Manual run (**Actions → Container image → Run workflow**) | yes | when run on `main` |

The image is about the environment, not the application: a change to the
sources, to a manifest or lockfile, or to a script outside `container/`
does not start the workflow. The seeds the image carries catch up at the
weekly rebuild; until then the bootstrap and the package manager fetch what
is missing.

Every run lints the scripts in `container/`, executes the image smoke test,
then the bootstrap and the `--project` smoke test against the checkout. A
manual run can also tick *full_check*. Nothing is published unless every
step passes. Dependabot updates `container/common` with a pull request,
which runs the same checks.

## What the image does not contain

- TODO: what the bootstrap installs instead, and why.
- **Anything personal:** git identity, GitHub login and caches are created in
  your home by the bootstrap.
- **sudo:** the development user cannot become root.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `Permission denied` on `/workspace` | Rootless Podman: use `--userns=keep-id:uid=1000,gid=1000` and mount with `:Z` |
| `git` refuses the checkout (`dubious ownership`) | Run `@PROJECT@-bootstrap` (marks it safe) |
| `this shell lacked ...` | You entered without the image environment; open a login shell (`bash -l`) |
| TODO | TODO |
