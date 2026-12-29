# Building

## CI

Pushes to `main`, pull requests, a daily schedule at 08:00 UTC and manual
dispatches all trigger a build.

Two jobs are defined:

- **Validate Recipe** runs `bluebuild validate recipes/recipe.yml`, which
  checks the recipe against the published JSON schema. The same job also
  checks the app bundles, runs the resolver's unit tests, checks the kernel
  module script's syntax and audits the workflows. It runs on every trigger,
  the daily schedule included, in parallel with the build rather than in
  front of it.
- **Build Custom Image** first runs `scripts/resolve-base.py --write` to pick
  the newest base image whose kernel has a matching kernel-module bundle —
  `latest`, or a recent dated tag at most 7 days old — then builds the image
  and pushes it. If no recent base matches, the build fails before it starts.

The workflow lives in
[`.github/workflows/build.yml`](../.github/workflows/build.yml). A push to
`main` that only touches Markdown files does not trigger a build; pull
requests are always built.

## Required secrets

Set this in the repository's **Settings → Secrets and variables → Actions** on
GitHub:

| Secret | Value |
|---|---|
| `SIGNING_SECRET` | the cosign **private** key (PEM). Must match the committed `cosign.pub`. |

The image is published to `ghcr.io/ammunoz/moonos` — the namespace is the
repository owner and the name comes from the recipe. The push itself uses
`GITHUB_TOKEN`, so it needs no secret of its own.

The private key is never committed — `.gitignore` excludes `cosign.key` and
`cosign.private`. It signs the moonOS image; the kernel-module bundle is
verified separately with Universal Blue's key in
[`modules/kernel-modules/cosign.pub`](../modules/kernel-modules/cosign.pub).

## Published tags

The CLI derives the tags from the event that triggered the build. Where
`<fedora>` is the Fedora version of the base image the build used,
`<timestamp>` is the build date as `YYYYMMDD` and `<short-sha>` is the
first seven characters of the commit:

| Trigger | Tags |
|---|---|
| Default branch — a push to `main` or the daily schedule | `latest`, `<timestamp>`, `<fedora>`, `<timestamp>-<fedora>`, `<short-sha>-<fedora>` |
| Pull request | `pr-<number>-<fedora>`, `<short-sha>-<fedora>` |

Only a default-branch build moves `latest`.

## Netinstall ISO

`.github/workflows/iso.yml` is run by hand (**Actions → netinstall-iso → Run
workflow**). It downloads Fedora's Everything netinstall ISO for the given
release, checks it against Fedora's signed checksum file, injects a kickstart
from `installer/` with `mkksiso` in a privileged container that holds no
secrets. A second, unprivileged job checks the ISO's hash, signs it with
`SIGNING_SECRET` and uploads it to the `installer` release, replacing the
previous one. Run it after each Fedora major release.

There are three kickstarts: the default, one for evaluating the native `bootc`
kickstart command, and an experimental one that checks the image signature
during installation:

| Variant | Kickstart | Published as |
|---|---|---|
| `ostreecontainer` (default) | `installer/moonos-ostreecontainer.ks` | `moonos-netinstall.iso` |
| `bootc` | `installer/moonos-bootc.ks` | `moonos-netinstall-bootc.iso` |
| `ostreecontainer-signed` (experimental) | `installer/moonos-ostreecontainer-signed.ks` | `moonos-netinstall-signed.iso` |

The default installer pulls the image without checking its signature. The
`ostreecontainer-signed` variant writes the moonOS public key and a container
signature policy into the installer environment before the pull (`%pre`), so
a modified or unsigned image is refused. It replaces the default once a VM test
shows that an install from `:latest` succeeds and an install pointed at an
unsigned tag (a PR build) fails, as its header describes.

Before the `bootc` variant replaces the default, install it in a VM and check:

1. `bootc status` shows the image the system tracks.
2. `bootc switch` to an unsigned image (for example one pushed to a local
   registry) is refused. Run the same check on the default variant as the
   control. If the `bootc` variant accepts it, its updates are not signature
   checked: keep the default.
3. `restorecon -nRv /etc /var` reports nothing.
4. The first boot reaches the greeter, the user created in Anaconda can log
   in, and `initial-setup` does not start.

Delete the losing kickstart once that is settled.

## Building locally

```bash
bluebuild build -v recipes/recipe.yml
```

See the [BlueBuild local build guide](https://blue-build.org/how-to/local/).
A local build does not push; add `--push` plus `--registry`/`--username`/
`--password` to publish.

Before a local build, run the resolver to see which base image it picks:

```bash
python3 scripts/resolve-base.py
```

Without `--write` it only reports. If it reports a fallback, run it with
`--write`, build, then restore the recipe:

```bash
python3 scripts/resolve-base.py --write
bluebuild build -v recipes/recipe.yml
git restore recipes/recipe.yml
```

`git restore` discards any other uncommitted edits to that file. Never commit
a dated tag: the recipe stays on `image-version: latest`.

See [kernel-modules.md](kernel-modules.md) for how the base is chosen and why
the build stops without a matching bundle.

## See also

- [kernel-modules.md](kernel-modules.md) — the resolver and the kernel-match check in detail
- [image-composition.md](image-composition.md) — what goes into the image
- [upstream-template.md](upstream-template.md) — syncing with the upstream template
