# `files/`

Drop-in directories that BlueBuild modules read at build time.

```
files/
├── dnf/
│   ├── tailscale-repo.gpg        Tailscale's repository signing key
│   ├── tailscale.repo            Tailscale's repository
│   └── terra.repo                the Terra repository definition
├── system/                       copied into the image root
│   ├── etc/
│   │   ├── dconf/
│   │   │   └── db/local.d/
│   │   │       └── 00-moonos-fonts
│   │   ├── fonts/
│   │   │   └── conf.d/
│   │   │       └── 50-moonos-fonts.conf
│   │   ├── greetd/
│   │   │   └── config.toml
│   │   ├── profile.d/
│   │   │   ├── micro.sh
│   │   │   └── terminal.sh
│   │   ├── skel/
│   │   │   └── .zshrc
│   │   ├── xdg/
│   │   │   ├── kitty/
│   │   │   │   └── kitty.conf
│   │   │   ├── mimeapps.list
│   │   │   ├── noctalia/
│   │   │   │   └── 00-moonos.toml
│   │   │   ├── umbriel/
│   │   │   │   └── config.toml
│   │   │   └── xdg-terminals.list
│   │   └── zsh/
│   │       └── moonos.zsh
│   └── usr/
│       ├── lib/
│       │   ├── NetworkManager/
│       │   │   └── conf.d/
│       │   │       └── 50-moonos-iwd.conf
│       │   ├── environment.d/
│       │   │   ├── 90-micro-editor.conf
│       │   │   ├── 92-cursor.conf
│       │   │   └── 95-terminal.conf
│       │   ├── sysusers.d/
│       │   │   └── noctalia-greeter.conf
│       │   └── tmpfiles.d/
│       │       ├── moonos-wifi.conf
│       │       └── noctalia-greeter.conf
│       ├── libexec/
│       │   └── moonos/
│       │       ├── enroll-akmods-key
│       │       └── update-notify
│       └── share/
│           ├── applications/
│           │   └── moonos-micro.desktop
│           └── moonos/
│               └── starship.toml
└── systemd/
    ├── system/
    │   ├── bootc-fetch-apply-updates.service.d/
    │   │   └── moonos.conf
    │   ├── moonos-akmods-key.service
    │   └── moonos-greeter-setup.service
    └── user/
        ├── moonos-update-notify.service
        └── moonos-update-notify.timer
```

## `files/system/` — copied into the image

Everything under `files/system/` is copied to the root of the image (`/`) by
the [`files` module](https://blue-build.org/reference/modules/files/).

Enable it in `recipes/recipe.yml`:

```yaml
modules:
  - type: files
    files:
      - source: system
        destination: /
```

Two things to know:

- `/etc` at build time becomes `/usr/etc` at runtime, which is where Atomic
  Fedora keeps system configuration. Files you need at the *real* `/etc` have
  to be written by the [`script` module](https://blue-build.org/reference/modules/script/).
- Do not copy into `/home`, `/opt`, `/srv`, `/root`, `/usr/local`, `/mnt` or
  `/tmp` — `rpm-ostree` symlinks those directories, and the `files` module
  cannot write to them.

### What is currently in the image

| File | Purpose |
|---|---|
| `etc/profile.d/micro.sh` | sets `EDITOR`/`VISUAL`/`GIT_EDITOR` to `micro` for login shells |
| `etc/profile.d/terminal.sh` | sets `TERMINAL=kitty` for login shells |
| `etc/ssh/sshd_config.d/50-moonos.conf` | if sshd is enabled: keys only, no root login |
| `etc/dconf/db/local.d/00-moonos-fonts` | the GTK interface and monospace fonts; compiled by `dconf update` in the recipe |
| `etc/fonts/conf.d/50-moonos-fonts.conf` | Mona Sans and Monaspace Neon NF as the fontconfig `sans-serif` and `monospace` defaults |
| `etc/greetd/config.toml` | replaces Fedora's greetd configuration: the Noctalia greeter on VT 1, as the `greeter` account. It stays in `/etc` because `noctalia-greeter-apply-appearance` reads it too. Being a whole file, it does not pick up settings a newer greetd package adds; and like any `/etc` file, a local edit survives image updates instead of being replaced |
| `etc/skel/.zshrc` | zsh defaults copied into every new account: the history settings |
| `etc/xdg/kitty/kitty.conf` | system-wide kitty configuration: Monaspace Neon NF, the Nord colours, the `icat` kitten |
| `etc/xdg/mimeapps.list` | which application opens which file type |
| `etc/xdg/noctalia/00-moonos.toml` | Noctalia defaults for every account: DDC/CI brightness for external monitors, the polkit agent |
| `etc/xdg/umbriel/config.toml` | system-wide Umbriel configuration: starts Noctalia, appearance, `kitty` on `Mod+Return` |
| `etc/xdg/xdg-terminals.list` | kitty, for applications that ask `xdg-terminal-exec` for a terminal |
| `etc/zsh/moonos.zsh` | the starship prompt and the type-ahead completion, for every account |
| `usr/lib/NetworkManager/conf.d/50-moonos-iwd.conf` | makes iwd NetworkManager's Wi-Fi backend |
| `usr/lib/environment.d/90-micro-editor.conf` | sets `EDITOR`/`VISUAL`/`GIT_EDITOR` to `micro` for systemd services and user sessions |
| `usr/lib/environment.d/92-cursor.conf` | sets `XCURSOR_THEME=Adwaita` and `XCURSOR_SIZE=24` for systemd services and user sessions |
| `usr/lib/environment.d/95-terminal.conf` | sets `TERMINAL=kitty` for systemd services and user sessions (the Flatpak exports come from flatpak's own environment generator) |
| `usr/lib/sysctl.d/60-moonos.conf` | `ptrace` limited to children, `kexec` disabled |
| `usr/lib/sysusers.d/noctalia-greeter.conf` | creates the `greeter` account the Noctalia greeter runs as |
| `usr/lib/tmpfiles.d/moonos-wifi.conf` | removes the Wi-Fi backend file older builds wrote to `/etc`, so iwd applies on upgraded systems |
| `usr/lib/tmpfiles.d/noctalia-greeter.conf` | creates `/var/lib/noctalia-greeter`, owned by `greeter` |
| `usr/bin/moon` | the `moon` helper; runs the recipes in `usr/share/moonos/just/` |
| `usr/libexec/moonos/enroll-akmods-key` | stages the MOK enrolment; also runnable by hand |
| `usr/libexec/moonos/update-notify` | notifies once per staged update; run hourly by `moonos-update-notify.timer` |
| `usr/share/applications/moonos-micro.desktop` | micro, in a kitty window; micro ships no desktop file |
| `usr/share/moonos/bundles/` | the app bundle lists `moon install` reads; `defaults.list` mirrors the recipe's default Flatpaks |
| `usr/share/moonos/just/` | the `moon` recipes: account, system, bundles and config |
| `usr/share/moonos/starship.toml` | the prompt theme; used unless the account has a `~/.config/starship.toml` |

The `environment.d` files are the important ones — they are what covers a terminal
opened from the graphical session, where `/etc/profile.d` is never sourced.

### Why the greeter account is in `sysusers.d`

On ostree systems a user created with `useradd` from a `%post` scriptlet only
ends up in the writable `/etc` overlay and disappears on the next deployment.
`systemd-sysusers` recreates the account from `/usr` on every boot, which is
why the greeter account is declared that way.

## `files/dnf/` — repository definitions

`.repo` files placed here can be added to the image with the `dnf` module:

```yaml
modules:
  - type: dnf
    repos:
      files:
        add:
          - terra.repo
          - tailscale.repo
      keys:
        - https://repos.fyralabs.com/terra%OS_VERSION%/key.asc
        - https://pkgs.tailscale.com/stable/fedora/repo.gpg
```

The `dnf` module substitutes `%OS_VERSION%` with the `VERSION_ID` field of
`/usr/lib/os-release`, which is how the Terra key URL follows the Fedora
release of the base image. The module removes any repository it added once
the packages are installed.

`terra.repo` carries `$releasever` in its URLs, so it follows the Fedora
release of the base image without the file having to be renamed. It has no
`skip_if_unavailable`: the compositor and the greeter only come from Terra,
so an unreachable Terra has to stop the build.

`tailscale.repo` is a copy of Tailscale's own repository file with
`skip_if_unavailable=True` added, so that Tailscale's servers being
unreachable falls back to Fedora's copy of the package instead of failing
the build.

## `files/systemd/` — systemd units

The [`systemd` module](https://blue-build.org/reference/modules/systemd/) copies
`files/systemd/system/` to `/usr/lib/systemd/system/` and
`files/systemd/user/` to `/usr/lib/systemd/user/`, then enables the units
listed under `system.enabled` / `user.enabled`.

| Unit | Purpose |
|---|---|
| `moonos-akmods-key.service` | enrols the kernel module signing key in the MOK on first boot |
| `moonos-greeter-setup.service` | creates the Noctalia greeter's state before greetd starts |
| `bootc-fetch-apply-updates.service.d/moonos.conf` | keeps the base image's update timer to downloading and staging updates, so it never reboots a running desktop |
| `moonos-update-notify.service`, `.timer` (user) | tells the user once per staged update that a reboot applies it; runs hourly |

## Build-time commands

There is no `files/scripts/` directory: the recipe's `script` modules only use
`snippets:`, which each run in their own `/bin/sh` subshell with `set -eu`.
The `files` module runs before them, so a snippet can check or adjust what it
dropped in.
