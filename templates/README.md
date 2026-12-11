# Templates

Starting points for every file of a project's container
([RULES.md](../RULES.md), section 3). From the project's root, with this
repository as the `container/common` submodule:

```bash
git submodule add https://github.com/paolo-santucci/common-container container/common

T=container/common/templates
cp $T/Containerfile $T/bootstrap.sh $T/smoke-test.sh $T/profile.sh container/
cp $T/dockerignore .dockerignore
mkdir -p .github/workflows
cp $T/container.yml .github/workflows/container.yml
cp $T/dependabot.yml .github/dependabot.yml        # or merge into an existing one
cp $T/CONTAINER.md CONTAINER.md
chmod +x container/bootstrap.sh container/smoke-test.sh
```

Then replace the placeholders:

| Placeholder | Value | Example |
| --- | --- | --- |
| `@PROJECT@` | The project name (repository name, lowercase) | `foglietto` |
| `@TITLE@` | The project's name as written in prose | `Foglietto` |
| `@DESCRIPTION@` | One line, for the image label | `Development environment for Foglietto` |
| `@SPDX@` | The project's licence identifier | `AGPL-3.0-only` |

```bash
grep -rl '@PROJECT@\|@TITLE@\|@DESCRIPTION@\|@SPDX@' container .dockerignore .github CONTAINER.md \
  | xargs sed -i -e 's/@PROJECT@/foglietto/g' -e 's/@TITLE@/Foglietto/g' \
      -e 's/@DESCRIPTION@/Development environment for Foglietto/g' -e 's/@SPDX@/AGPL-3.0-only/g'
grep -rn 'TODO' container .dockerignore .github CONTAINER.md     # what is left to decide
```

| File | Goes to | What to fill in |
| --- | --- | --- |
| [Containerfile](Containerfile) | `container/Containerfile` | Base image, the project's packages, the stacks (the template shows Rust), seeds |
| [bootstrap.sh](bootstrap.sh) | `container/bootstrap.sh` | `cc_is_checkout`, `CC_REPO_BRANCH`, the stack modules and `cc_project_steps` |
| [smoke-test.sh](smoke-test.sh) | `container/smoke-test.sh` | `CC_ENV_VARS`, `CC_EXTRA_TOOLS`, `cc_smoke_image`, `cc_smoke_project` |
| [profile.sh](profile.sh) | `container/profile.sh` | The same values as the Containerfile's `ENV`, plus what depends on `$HOME` |
| [dockerignore](dockerignore) | `.dockerignore` | Re-include what the image copies from the checkout (pin files, manifests for seeds) |
| [container.yml](container.yml) | `.github/workflows/container.yml` | Branches, paths, build arguments, the project's smoke options |
| [dependabot.yml](dependabot.yml) | `.github/dependabot.yml` | Nothing, unless the project already has one: merge the entry |
| [CONTAINER.md](CONTAINER.md) | `CONTAINER.md` | Every `TODO`; delete what does not apply, keep the section order |
| [AGENTS.container.md](AGENTS.container.md) | A section of the project's `AGENTS.md` | `@PROJECT@` |

Finally, add the short container section to `README.md` (RULES.md section
12), build the image locally (`podman build -f container/Containerfile -t
<project> .`), run `<project>-smoke-test` and the bootstrap in it, and open
a pull request: the workflow proves the rest.
