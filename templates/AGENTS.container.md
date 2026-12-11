## Development container

<!-- Paste this section into the project's AGENTS.md and replace @PROJECT@.
     Source: paolo-santucci/common-container, templates/AGENTS.container.md -->

The development environment is the image `ghcr.io/paolo-santucci/@PROJECT@`
(`container/`, guide `CONTAINER.md`), built by the rules in
`container/common/RULES.md`. When you work inside it:

- Run `@PROJECT@-bootstrap` once per container (idempotent; it never needs
  root) and `@PROJECT@-smoke-test` when the environment seems broken. Use
  `--project` to include the checkout, `--full` for what CI runs.
- There is **no sudo**. Never try to obtain root, add packages at run time or
  disable SELinux; if a package or tool is missing, change
  `container/Containerfile` and say so.
- Never accept a licence on the user's behalf (`--accept-…` flags): ask.
- Never store tokens, keys or personal data in the repository, the image or
  logs.

When you change the container:

- Follow `container/common/RULES.md`: names, layout, required packages,
  what goes in the image and what in the bootstrap.
- **Never edit `container/common/`**: it is a submodule. Common changes go to
  `paolo-santucci/common-container`, then the submodule is updated.
- Keep `CONTAINER.md` in sync in the same commit (sections and tables listed
  in `RULES.md`, section 12) and `README.md`'s container section.
- Before committing: `shellcheck container/*.sh`, `bash -n` on every
  changed script, and parse `.github/workflows/container.yml` as YAML.
- The `Container image` workflow is the proof: an image change is done when
  it is green on the pull request. Report the run; do not claim checks you
  did not run.

Android apps: the user runs them on the windowed emulator of the
`android-dev-support` distrobox. Never run this repository's scripts or
builds in that box. If this image has `android-headless`
(`container/common/docs/android-headless-emulator.md`), you run the app
yourself on the headless emulator in this container:
`android-headless start`, install the app, `android-headless screenshot
FILE` to see the screen, `android-headless stop` when done. It needs
`/dev/kvm`: if it is missing, say that the box must be recreated with
`--kvm`.
