# moonOS

A custom **Fedora Atomic** desktop image built with
[BlueBuild](https://blue-build.org): the [Noctalia](https://noctalia.dev)
desktop shell running on the [Umbriel](https://github.com/noctalia-dev/umbriel)
Wayland compositor, with the Noctalia greeter as the login screen.

The image is published to `ghcr.io/ammunoz/moonos`.

## What's in it

| | |
|---|---|
| Base | `ghcr.io/blue-build/base-images/fedora-base` (tracks the current Fedora release) |
| Shell | `noctalia` — Noctalia desktop shell |
| Compositor | `umbriel-nightly` — Umbriel Wayland compositor |
| Login | `greetd` + `noctalia-greeter` |
| Terminal | `kitty` |
| Command shell | `zsh`, with the starship prompt and type-ahead completion |
| File manager | Luciole |
| Editor | `micro` — the default editor, also aliased as `nano` and `rnano` |
| Kernel modules | `xone`, `xpadneo`, `v4l2loopback`, `openrazer` |
| Fonts | Cantarell, Noto Sans/Serif/Mono, Noto Color Emoji, plus Mona Sans (interface), Monaspace (Neon for the terminal, Argon and the rest for editors) and Commit Mono (a Nerd Font) |
| Desktop extras | `file-roller` (archives), `pavucontrol` (audio mixer), `seahorse` (Passwords and Keys), `ddcutil` (external monitor brightness) |
| Audio | PipeWire follows the track's sample rate (44.1–192 kHz) instead of forcing 48 kHz, with higher resampler quality; a connected USB DAC is preferred as the output |
| Music | rmpc + MPD; `moon listen start` gives one player (rmpc, Plexamp or spotatui) sole use of the USB DAC |
| Flatpaks (system) | Flatseal, Calculator, Document Viewer, Image Viewer |
| Flatpaks (user) | Bitwarden, LibreOffice, LibreWolf, mpv |
| App bundles | gaming, creative, media, comms, rip — installed on request with `moon install` |
| Desktop apps | Luciole (file manager and file picker), network connection editor |
| Networking | NetworkManager with `iwd` for Wi-Fi; `wpa_supplicant` for wired 802.1X; Tailscale |
| Power | `tuned` with `tuned-ppd`, which drives the shell's power-profile switch |
| Command-line tools | `btop` (aliased as `htop`), `fzf`, `zoxide`, `ripgrep`, `fd` |
| Replaced | `nano` and `vim` with `micro`; `firefox` with the LibreWolf Flatpak |

`EDITOR`, `VISUAL` and `GIT_EDITOR` are set to `micro` for both systemd
sessions and login shells. There is no `vi` on this image, so anything that
shells out to an editor needs one of those three variables set.

## Flatpak scopes

Flatpaks are installed in two passes:

| Scope | When |
|---|---|
| system | during boot, once, for every user |
| user | on the **first login** of each user |

The browser (LibreWolf), Bitwarden, mpv and LibreOffice are user scope, so
they arrive after you log in the first time — not at first boot.

## App bundles

Everything else comes in optional bundles of Flathub apps, installed for
your account only:

| Bundle | Apps |
|---|---|
| `gaming` | Steam, Heroic, MangoHud, Moonlight |
| `creative` | Krita, Blender, Kdenlive |
| `media` | OBS Studio, Plexamp, EasyEffects |
| `comms` | Discord, Zoom, Betterbird |
| `rip` | fre:ac, HandBrake |

```sh
moon bundles          # list them; * marks what is installed
moon install gaming
moon remove gaming    # keeps apps the defaults or another bundle list
moon install all -y   # every bundle, without asking
```

Accounts created before bundles existed keep the apps they already had.

## Music and listening mode

Local music lives in `~/Music` and plays with **rmpc** (a terminal client for
MPD) at the normal system volume. `mpDris2` exposes it to Noctalia's media
widget, so playback can be controlled there. **Plexamp** (from the `media`
bundle) and **spotatui** play through PipeWire as usual.

**spotatui**, a terminal Spotify client, is part of the image. For lossless
playback it uses Spotify Soloist, which moonOS does not ship: you need
Spotify Premium and your own API key. In spotatui open **Settings → Soloist
Path → Download from Spotify**, choose `soloist` as the playback engine, and
save your key. Soloist builds expire after 90 days; download a new one the
same way. In Spotify set the volume to 100% and turn off normalisation,
equalizer and crossfade.

For a dedicated listening session, `moon listen start` lets one player use
the USB DAC by itself and mutes every other app:

- **rmpc** plays straight to the DAC through ALSA, bypassing PipeWire.
- **Plexamp** and **spotatui** stay on PipeWire as the only app pointed at
  the DAC. Set Plexamp's audio output to **Default**.

The DAC is set to full volume for the session, so **turn its knob down before
starting**, then use the knob. Other apps are silent until the session ends.
Pause anything else that was using the DAC first; anything pinned to it gets
a warning. `moon listen stop` — or quitting the player — restores the normal
output and volume. A reboot, or closing the session's terminal, also ends the
session.

The headphones item in the bar, next to the playback widget, shows the
session and opens the same menu on click: Start, Stop and the preset. Today
only the **pure** preset (no processing) is available; EasyEffects presets
are planned.

`moon audio-direct on|off|status` is the manual version for MPD alone, and
`moon listen preset` chooses the preset (`--current` shows the saved one).
If EasyEffects is running, a session closes it and restarts it in the
background afterwards.

## The terminal and the file manager

The terminal is **kitty**. It is configured system-wide in
`/etc/xdg/kitty/kitty.conf`: Monaspace Neon in its Nerd Font build (which
carries the prompt's symbols), a Nord colour scheme and
<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>I</kbd> to show an image in the
terminal. A user's own `~/.config/kitty/kitty.conf` overrides it.

The file manager is **Luciole**, which is also the file picker. It is fully
keyboard-driven, and it opens folders from every other application.

## Fonts

| Role | Font | Set in |
|---|---|---|
| Interface (`sans-serif`, GTK) | Mona Sans | fontconfig and dconf |
| Terminal (`monospace`) | Monaspace Neon NF | fontconfig, dconf and kitty |
| Editors and IDEs | Monaspace Argon Var (or any other Monaspace family), Commit Mono | the editor's own settings |

Applications that ask the host's fontconfig for a generic family get these;
GTK applications read dconf (Flatpaks only through the settings portal, if
the portal backend passes the font keys on). Flatpaks otherwise use their
runtime's fontconfig rules, though the host's fonts are available to them. Editors and browsers have
their own font settings, so set those there, for example in VS Code:

```json
"editor.fontFamily": "Monaspace Argon Var",
"editor.fontLigatures": "'calt', 'liga'"
```

`calt` is Monaspace's texture healing. The Nerd Font build is meant for
terminals; editors should use the variable fonts.

## The command shell

The command shell is **zsh**. The prompt is [starship](https://starship.rs),
which shows the directory, the state of the Git repository, the versions of
the languages in use and how long the last command took. The completion is
type-ahead: the menu appears while you type, <kbd>Tab</kbd> takes the top
match and the arrow keys pick another one.

Three more tools are wired in: <kbd>Ctrl</kbd>+<kbd>R</kbd> searches the
history with [fzf](https://github.com/junegunn/fzf), <kbd>Ctrl</kbd>+<kbd>T</kbd>
inserts a file path and <kbd>Alt</kbd>+<kbd>C</kbd> changes into a directory;
`z <part of a path>` jumps to a directory you use often
([zoxide](https://github.com/ajeetdsouza/zoxide)) and `zi` picks one
interactively; `htop` opens [btop](https://github.com/aristocratsoftware/btop).

All of this is set up system-wide, in `/etc/zsh/moonos.zsh`, which zsh reads for
every interactive shell — so an account that was created before the image
existed gets them as well, without copying anything.

The prompt theme the image ships is `/usr/share/moonos/starship.toml`, in the
same Nord colours as the terminal. starship has no system-wide configuration
path, so `/etc/zsh/moonos.zsh` points it there unless the account has a
`~/.config/starship.toml` of its own. To take the theme over:

```bash
cp /usr/share/moonos/starship.toml ~/.config/starship.toml
```

**zsh is the login shell for new accounts.** An account that already exists
keeps the shell it was created with, and can switch:

```bash
chsh -s /bin/zsh
```

A new account also gets `/etc/skel/.zshrc`, which adds the history settings.
Everything else — the prompt, the completion — is in the system files.

## Opening files

The image has default applications for the file types it can handle, in
`/etc/xdg/mimeapps.list`:

| Type | Opens with |
|---|---|
| Images | Image Viewer (Loupe) |
| PDF and EPUB | Document Viewer (Evince) |
| Audio and video | mpv |
| Archives | Archive Manager (file-roller) |
| Office documents | LibreOffice |
| Web pages | LibreWolf |
| Text and code | micro, in a kitty window |
| Folders | Luciole |

The Flatpaks in the first six rows are installed with the image or on the
first login, so the association starts working once the Flatpak in question
is there. A user can override any of it in `~/.config/mimeapps.list`.

## Printers

Most current printers are found on the network automatically (driverless
IPP), with nothing to set up. For anything else, `moon printers` opens the
CUPS administration page in the browser; log in with an administrator
account (a member of `wheel`, like the account created at installation).

## Kernel modules

The kernel modules are prebuilt by Universal Blue for the exact kernel of the
base image, so the image needs neither a compiler nor `kernel-devel`.

| Module | For |
|---|---|
| `xone` | Xbox One controllers over USB |
| `xpadneo` | Xbox One controllers over Bluetooth |
| `v4l2loopback` | virtual cameras |
| `openrazer` | Razer devices (with the daemon from Terra) |
| `wl` | Broadcom wireless cards. Off: commented out in `modules/akmods/akmods.sh`. Turning it on also needs NetworkManager's `wpa_supplicant` Wi-Fi backend, since iwd does not work with `wl` |

The bundle is built for one kernel at a time, so the build checks that the
base image and the bundle agree before it starts. If they disagree the build
stops rather than publishing an image that is missing its modules.

### Secure Boot

The modules are signed with Universal Blue's key, which a Secure Boot system
has to trust before the kernel will load them. moonOS ships the certificate
at `/etc/pki/akmods/certs/akmods-ublue.der` and stages it for enrolment on
first boot:

```bash
sudo /usr/libexec/moonos/enroll-akmods-key
```

That writes the key into the machine's MOK. **Reboot and choose "Enroll MOK"
in the MOK Manager** — that last step happens in the firmware, before the
kernel starts, so it cannot be done for you. On a system without Secure Boot
the modules load straight away and none of this is needed.

## Installing

There are two supported ways to get moonOS onto a machine.

> The image used to be published to `git.ajiky.com/iky/moonos`. That
> registry is gone, so a rebase pointing at it has to be pointed at
> `ghcr.io/ammunoz/moonos` instead.

### 1. Rebase an existing Atomic Fedora installation

This is the quickest path if you already run Fedora Atomic. The user account
you have stays as it is; `initial-setup` sees that the account is already
configured and does nothing.

```bash
# first switch to the image without a signature check, to get the moonOS
# signing key and container policy installed
sudo bootc switch ghcr.io/ammunoz/moonos:latest
systemctl reboot
```

```bash
# then switch again, this time enforcing the signature policy
sudo bootc switch --enforce-container-sigpolicy ghcr.io/ammunoz/moonos:latest
systemctl reboot
```

The `latest` tag automatically points at the most recent build from the
default branch. moonOS builds on the current Fedora release, so when Fedora
ships a new release, `latest` moves to it with no action on your part.

To hold off on a new release for a while, rebase to the tag named after
the one you are on (for example `:45`). That tag stops receiving updates
once moonOS moves to the next release, so treat it as a short-term hold and
rebase back to `latest` when you are ready. Builds from the default branch
are also published as `<timestamp>-<fedora>` and `<short-sha>-<fedora>`, so
you can rebase to an exact earlier build, and
`moon rollback` returns to the deployment you booted before an update.
The full tag list is in [documents/building.md](documents/building.md#published-tags).

### 2. Install from an ISO

Download `moonos-netinstall.iso` from the
[installer release](https://github.com/ammunoz/moonOS/releases/tag/installer)
and write it to a USB stick. It is Fedora's own netinstall ISO with a moonOS
kickstart added. It does not carry the image itself; Anaconda downloads
`ghcr.io/ammunoz/moonos:latest` during the installation. That means:

- **The installation needs internet**, and downloads a few GB. Wi-Fi can be
  set up in Anaconda's *Network & Host Name* screen and works on most
  hardware. If your network does not show up, use USB tethering from a phone
  or a wired connection.
- **You always get the current image**, so a broken build on install day
  means a broken installation; installing again a day later gets the fix.

Verify the download first, with the `cosign.pub` file from this repository:

```bash
sha256sum -c moonos-netinstall.iso.sha256
cosign verify-blob --key cosign.pub --bundle moonos-netinstall.iso.bundle moonos-netinstall.iso
```

The pull during installation is not signature checked, because the installer
has no copy of the key; the installed system is then switched to the signed
image, so every update after that is.

Anaconda creates the user account during the installation, so `initial-setup`
has nothing left to do on the first boot.

### First boot on a bare machine

Installing the container onto a machine without an account (`rpm-ostree
install`) leaves you without a user, which is what `initial-setup` is for: it
starts a text wizard on `tty7` before the greeter appears and lets you create
the account, set the time zone and set the root password. It disables itself
after it has run.

## Verifying the signature

Images are signed with [Sigstore](https://www.sigstore.dev/)'s
[cosign](https://github.com/sigstore/cosign). Verify with the `cosign.pub`
file from this repository:

```bash
cosign verify --key cosign.pub ghcr.io/ammunoz/moonos:latest
```

Only builds of `main` are signed; `pr-*` images are not.

Each signed build also publishes two artifacts on its GitHub Actions run:
`sbom.cdx.json`, a CycloneDX software bill of materials (every package and
version, readable by scanners such as Trivy or Grype), and `package-diff`,
the package changes against the previous image, which also appear in the
run's summary.

## Passwords and the keyring

The shell stores the encryption key for its clipboard history and calendar
cache in the desktop Secret Service, which `gnome-keyring` provides. Password
quality for local accounts is already enforced by `pam_pwquality`.

**Check this on the first login.** Open *Passwords and Keys* (`seahorse`) and
make sure the **Login** keyring is the default:

- If a different keyring is the default, the shell cannot read its clipboard
  history or calendar credentials until a second login unlocks it.
- The symptom is subtle — the clipboard panel is empty after every reboot, and
  the calendar never appears.

## The moon helper

`moon` runs small maintenance recipes. `moon` on its own lists them.

| Command | What it does |
|---|---|
| `moon status` | the deployments, the kernel, whether the kernel module key is enrolled, and whether updates are signature-checked |
| `moon changelog` | package changes between the booted and the staged or previous deployment |
| `moon rollback` | boot the previous deployment next time |
| `moon enroll-mok` | stage the kernel module key for enrolment (Secure Boot) |
| `moon printers` | open the CUPS printer setup in the browser |
| `moon firewall <service>` | open a firewalld service, for example `kdeconnect`, after asking |
| `moon chsh [shell]` | make zsh (or another shell) the login shell |
| `moon flatpaks` | install the default Flatpaks now instead of at the next login |
| `moon bundles`, `moon install <bundle>`, `moon remove <bundle>` | optional app bundles, see [App bundles](#app-bundles) |
| `moon listen start`, `moon listen stop` | a listening session with sole use of the USB DAC, see [Music and listening mode](#music-and-listening-mode) |
| `moon listen preset [name]` | choose the listening preset (`pure` today); `--current` shows the saved one |
| `moon audio-direct on\|off\|status` | switch MPD alone between PipeWire and direct ALSA output |
| `moon defaults` | drop your own default-application choices so the moonOS ones apply again |

The recipes live in `/usr/share/moonos/just/` and run with
[just](https://just.systems).

## Configuration on the image

| What | Where |
|---|---|
| Umbriel compositor | `/usr/etc/xdg/umbriel/config.toml` — system-wide default, users can override it in `~/.config/umbriel/config.toml` |
| Terminal | `/etc/xdg/kitty/kitty.conf` — system-wide kitty configuration, users can override it in `~/.config/kitty/kitty.conf` |
| Command shell | `/etc/zsh/moonos.zsh` — the starship prompt and the type-ahead completion, for every account |
| Shell defaults | `/etc/skel/.zshrc` — copied into every new account: the history settings |
| Prompt theme | `/usr/share/moonos/starship.toml` — used unless the account has a `~/.config/starship.toml` |
| Default shell | `/etc/default/useradd` — zsh for new accounts |
| Terminal variable | `/usr/lib/environment.d/95-terminal.conf` and `/etc/profile.d/terminal.sh` — set `TERMINAL=kitty` |
| Default applications | `/etc/xdg/mimeapps.list` — which application opens which file type |
| Default terminal | `/etc/xdg/xdg-terminals.list` — kitty, for applications that ask `xdg-terminal-exec` |
| Fonts | `/etc/fonts/conf.d/50-moonos-fonts.conf` — Mona Sans and Monaspace Neon NF as the `sans-serif` and `monospace` defaults; `/etc/dconf/db/local.d/00-moonos-fonts` — the same for GTK. A user's own gsettings override the GTK fonts; a user fontconfig rule has to use `binding="strong"` to override the generics |
| Shell defaults | `/etc/xdg/noctalia/00-moonos.toml` — DDC/CI brightness and the polkit agent, for every account; the user's own config and the settings UI override it |
| Cursor | `/usr/lib/environment.d/92-cursor.conf` — Adwaita, size 24 |
| moon helper | `/usr/bin/moon` and `/usr/share/moonos/just/` |
| Noctalia shell | `~/.config/noctalia/config.toml` — the shell reads every `*.toml` in that directory |
| Noctalia state | `~/.local/state/noctalia/settings.toml` — written by the settings UI, do not edit by hand |
| Wi-Fi backend | `/usr/lib/NetworkManager/conf.d/50-moonos-iwd.conf` — iwd; a file in `/etc/NetworkManager/conf.d/` overrides it |
| Login screen | `/etc/greetd/config.toml` — greetd starts the Noctalia greeter as the `greeter` account |
| Greeter account | `greeter`, created by `systemd-sysusers` on every boot |
| Editor variables | `/usr/lib/environment.d/90-micro-editor.conf` and `/etc/profile.d/micro.sh` |
| Kernel module key | `/etc/pki/akmods/certs/akmods-ublue.der` — enrolled in the MOK on first boot |

Wi-Fi uses `iwd`. `wpa_supplicant` is installed as well, because
NetworkManager uses it for wired 802.1X.

## Known limitations

- **User-scope Flatpaks arrive on the first login**, not at first boot. The
  file types that they handle — web pages, audio, video, office documents —
  have no application until then.
- **Only new accounts get zsh as their login shell.** An account that
  already exists keeps bash until it runs `chsh -s /bin/zsh`, and an
  account created by the Anaconda installer during an ISO installation
  gets bash as well, because Anaconda takes the shell from the installer's
  own defaults. The prompt and the completion work in zsh either way.
- **No NVIDIA driver.** The image ships the standard Mesa stack only.
- **No `nct6687d`.** Universal Blue builds that module in their `extra`
  bundle, which is not published for Fedora's mainline kernel, and Fedora
  only ships it as a source package that has to be compiled against the
  running kernel.
- **The kernel modules need a matching kernel.** They are prebuilt for one
  kernel at a time, so they are tied to the base image's kernel. A rebase
  brings the matching modules with it. When the base image and Universal
  Blue's bundle are on different kernels — for a day or so after a new
  kernel or Fedora release — the build refuses to publish, so the last good
  image stays current until Universal Blue rebuilds the bundle.
- **Updates apply on the next reboot.** A new image is downloaded and
  staged in the background; a notification says when one is ready.
  Rebooting switches to it, and `rpm-ostree rollback` goes back.
- **Bitwarden and LibreWolf cannot talk to each other.** The browser
  extension works on its own, but its link to the Bitwarden desktop app
  (unlock with the desktop app) does not work between two Flatpaks.
- **Steam Input and Xbox controllers.** The `xpadneo` driver already
  handles Xbox controllers. If one misbehaves in Steam, untick *Xbox
  controller support* in Steam's controller settings.
- **X11 apps (Steam, Zoom) look soft on scaled displays**; Umbriel's
  `xwayland_native_resolution` setting trades that for small UI. Push-to-talk
  in X11 apps only works while the app has focus.
- **Apps from bundles register their own file types and links.**
  `/etc/xdg/mimeapps.list` only names apps every account has.
- **Disk encryption is off unless you ask for it.** Tick *Encrypt my data*
  in the installer's disk setup.
- **Flatpak permissions.** Several bundle apps get full access to the home
  folder. Flatseal, installed for everyone, shows and changes what each
  app may reach.
- **SSH is off, and key-only.** sshd is installed but disabled. If you
  enable it, `/etc/ssh/sshd_config.d/50-moonos.conf` refuses passwords and
  root logins.
- **Umbriel is nightly-only.** Expect compositor behaviour to change between
  builds.

## Development

This README is for people using moonOS. If you want to change it, the
contributor documentation lives in [`documents/`](documents/):

- [image-composition.md](documents/image-composition.md) — what goes into the image and where it comes from
- [kernel-modules.md](documents/kernel-modules.md) — the prebuilt kernel modules
- [building.md](documents/building.md) — CI, secrets, published tags, local builds
- [customising.md](documents/customising.md) — changing the image
- [upstream-template.md](documents/upstream-template.md) — syncing with the upstream BlueBuild template
