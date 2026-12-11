# Tests

The frameworks are tested the way projects use them: a small project,
**ccdemo**, is built into images following [RULES.md](../RULES.md), and
CI (`.github/workflows/ci.yml`) runs its bootstrap and smoke tests.

| Path | What |
| --- | --- |
| [fixture/](fixture) | The ccdemo project: a Rust program (`ccdemo 42`) with one crates.io dependency, a `justfile` and its `container/` scripts, written like a real project's |
| [ubuntu/Containerfile](ubuntu/Containerfile) | Ubuntu 24.04: base packages, user, profile, the Rust stack (toolchain in `/opt`, cargo seed of the fixture's dependencies), the frameworks |
| [fedora/Containerfile](fedora/Containerfile) | Fedora 44: base packages, user, profile, the frameworks, no toolchain (the fixture then reports Rust as missing) |

What CI checks, on both distributions:

1. the image smoke test (`ccdemo-smoke-test`): user, locale, every required
   tool exercised, the Rust toolchain and the seed;
2. the development user has no sudo;
3. the bootstrap with the fixture as the checkout, handed to uid 1000, and
   the **full** smoke test: the seed is copied into the home, `cargo build
   --offline` works from it, `just run` prints `ccdemo 42`, `cargo fmt
   --check` passes. It runs **twice**, with the same home, to prove the
   bootstrap is idempotent;
4. an unknown option is refused.

Run them locally from the repository root:

```bash
podman build -f tests/ubuntu/Containerfile -t ccdemo:ubuntu .
podman run --rm ccdemo:ubuntu ccdemo-smoke-test
podman run --rm --userns=keep-id:uid=1000,gid=1000 \
    -v "$PWD/tests/fixture":/workspace:Z \
    ccdemo:ubuntu ccdemo-bootstrap --non-interactive --smoke-level full
```

(The bootstrap needs the fixture to be a git checkout; CI copies it and runs
`git init` first. Building it writes `tests/fixture/target/`, which is
ignored.)

When you add a function, an option or a stack module, add a use of it to
the fixture or a check to its smoke test, so CI exercises it.
