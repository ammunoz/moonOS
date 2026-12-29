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
| Command shell | `zsh`, with the starship prompt, type-ahead completion and shared history for every account |
| SSH agent | `gcr-ssh-agent` — `SSH_AUTH_SOCK` is set for sessions and login shells; Git credentials use `libsecret` |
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
| `media` | OBS Studio, Plexamp, EasyEffects (and a spotatui launcher entry) |
| `comms` | Discord, Zoom, Betterbird |
| `rip` | fre:ac, HandBrake |

```sh
moon bundles          # list them; * marks what is installed
moon install gaming
moon remove gaming    # keeps apps the defaults or another bundle list
moon install all -y   # every bundle, without asking
```

Accounts created before bundles existed keep the apps they already had.

`moon install media` also adds a `spotatui` entry to this account's application
launcher; `moon remove media` removes it again.

## Music and listening mode

Local music lives in `~/Music` and plays with **rmpc** (a terminal client for
MPD) at the normal system volume. rmpc also has a desktop entry, so it can be
started from the launcher. `mpDris2` exposes it to Noctalia's media widget, so
playback can be controlled there. **Plexamp** (from the `media` bundle) and
**spotatui** play through PipeWire as usual.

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
`moon listen players` lists the players available on this system, and
`moon listen reset` undoes a listening session left behind by a reboot
(without touching any running player); the login service runs that reset
automatically. If EasyEffects is running, a session closes it and restarts it
in the background afterwards.

## The terminal and the file manager

The terminal is **kitty**. It is configured system-wide in
`/etc/xdg/kitty/kitty.conf`: Monaspace Neon in its Nerd Font build (which
carries the prompt's symbols), the built-in Noctalia dark palette and
<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>I</kbd> to show an image in the
terminal. The system file ends with an include of
`~/.config/kitty/themes/noctalia.conf`, the colours Noctalia renders for the
current theme. kitty reads only the first `kitty.conf` it finds, so a user's
own `~/.config/kitty/kitty.conf` replaces the system file rather than layering
on top of it (see [Known limitations](#known-limitations)).

The file manager is **Luciole**, which is also the file picker. It is fully
keyboard-driven, and it opens folders from every other application.

## Desktop, key bindings and themes

The desktop key bindings are set in the system Umbriel config:

| Keys | Action |
|---|---|
| <kbd>Mod</kbd>, <kbd>Mod</kbd>+<kbd>Space</kbd> | open the launcher |
| <kbd>Mod</kbd>+<kbd>Return</kbd> | open a kitty terminal |
| <kbd>Mod</kbd>+<kbd>E</kbd> | open Luciole |
| <kbd>Mod</kbd>+<kbd>S</kbd> | toggle the scratchpad |
| <kbd>Mod</kbd>+<kbd>Shift</kbd>+<kbd>S</kbd>, <kbd>Mod</kbd>+<kbd>Ctrl</kbd>+<kbd>S</kbd> | move a window to the scratchpad / restore it |
| <kbd>Mod</kbd>+<kbd>V</kbd> | open the clipboard panel |
| <kbd>Mod</kbd>+<kbd>Shift</kbd>+<kbd>L</kbd> | lock the session |
| <kbd>Print</kbd>, <kbd>Mod</kbd>+<kbd>Print</kbd>, <kbd>Shift</kbd>+<kbd>Print</kbd> | screenshot the active output, a region, or every output |
| <kbd>XF86AudioMicMute</kbd> | mute the microphones |
| power button | open the session menu |

<kbd>Mod</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd> and
<kbd>Mod</kbd>+<kbd>Ctrl</kbd>+<kbd>Space</kbd> are unbound. The touchpad has
natural scrolling and tap-to-click on. After 10 minutes idle the session locks;
after 11 minutes the screen turns off. The power button opens the session menu
in the desktop session and does nothing on the login screen (`systemd-logind`
is told to ignore it there). The login screen itself blanks after 5 minutes
idle, with the Adwaita cursor at size 24.

moonOS ships Noctalia's default dark palette. Switching the theme in Noctalia's
settings renders the current colours into the apps that have a Noctalia
template: **kitty** (running and new windows), **btop**, **GTK 3 and 4**
(including Flatpaks, which read the GTK config through the per-user Flatpak
overrides made on first login), **Qt 6** (through `qt6ct`), **Luciole** and
**Umbriel** itself. **LibreWolf** and **mpv** keep their own appearance, and
**Qt 5** apps stay unthemed; set those in the app if you want them to match.

With greeter auto-sync on, a theme change is also written to the login screen.
The polkit rule that lets the sync helper run without a password only allows
that one action for an active local administrator in the `wheel` group;
**any program running as an administrator can therefore change the login
screen's appearance and display layout without a password.** A non-admin
account may be asked for a password during theme sync.

Existing installs pick up the shipped greeter settings only when
`/var/lib/noctalia-greeter/greeter.toml` is missing: delete it and reboot
(`sudo rm -f /var/lib/noctalia-greeter/greeter.toml && sudo reboot`).
The greeter config is seeded only when missing, so local changes to it stay.

Each time Noctalia starts, `/usr/libexec/moonos/start-desktop` runs
`/usr/libexec/moonos/user-setup`, which seeds missing per-user config files
(btop, micro, qt6ct, mpv) without overwriting anything and sets the Flatpak
overrides once. An account with its own `~/.config/umbriel/config.toml`
that does not include `/etc/xdg/umbriel/config.toml` keeps its config and does
not get the new key bindings or this setup (see
[Known limitations](#known-limitations)).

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

The prompt theme the image ships is `/usr/share/moonos/starship.toml`. It uses
the named ANSI colours, so the prompt follows the terminal palette instead of
fixing colours of its own. starship has no system-wide configuration path, so
`/etc/zsh/moonos.zsh` points it there unless the account has a
`~/.config/starship.toml` of its own. To take the theme over:

```bash
cp /usr/share/moonos/starship.toml ~/.config/starship.toml
```

History settings (100,000 entries, shared between terminals, with duplicates
ignored) and the editing keys — <kbd>Home</kbd>, <kbd>End</kbd>,
<kbd>Delete</kbd> and <kbd>Ctrl</kbd>+arrow word movement — are in
`/etc/zsh/moonos.zsh` as well, so every account gets them, including accounts
created before the image. `/etc/skel/.zshrc` only points at the system file.
The type-ahead completion comes from `zsh-autocomplete`; if its async helper
cannot be loaded, zsh's own completion is used instead.

**zsh is the login shell for new accounts and for accounts created by the ISO
installer.** An account that already exists before rebasing keeps the shell it
was created with, and can switch:

```bash
moon chsh
# or: chsh -s /bin/zsh
```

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
| Text and code (including XML, CSV, TSV, YAML and plain README files) | micro, in a kitty window |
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
| `openrazer` | Razer devices (with the daemon from Terra). Run `moon razer` to add your account to `plugdev`, which Razer devices need; log out and back in afterwards |
| `wl` | Broadcom wireless cards. Off: commented out in `modules/kernel-modules/kernel-modules.sh`. Turning it on also needs NetworkManager's `wpa_supplicant` Wi-Fi backend, since iwd does not work with `wl` |

The bundle is built for one kernel at a time, so the modules are tied to the
base image's kernel. The build picks the newest base image whose kernel has a
matching bundle: `latest`, or else a recent dated image at most 7 days old.
It verifies the bundle's signature before installing it, and after a new
kernel or Fedora release the kernel can lag behind `latest` for a few days
while Universal Blue rebuilds the bundle. If no matching base within those 7
days exists, the build fails and the last good image stays current.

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

SSH keys use `gcr-ssh-agent`: the user unit `gcr-ssh-agent.socket` is enabled,
and `/usr/lib/environment.d/60-ssh-auth-sock.conf` sets
`SSH_AUTH_SOCK=${XDG_RUNTIME_DIR}/gcr/ssh` for sessions and login shells.
Add keys with `ssh-add` and check them with `ssh-add -l`. Git's credential
helper is `libsecret`, and new repositories start on `main` (`/etc/gitconfig`).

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
| `moon listen players` | list the players available on this system |
| `moon listen reset` | undo a listening session left behind by a reboot, without touching running players |
| `moon audio-direct on\|off\|status` | switch MPD alone between PipeWire and direct ALSA output |
| `moon razer` | add your account to `plugdev` so it can configure Razer devices |
| `moon defaults` | drop your own default-application choices so the moonOS ones apply again |

The recipes live in `/usr/share/moonos/just/` and run with
[just](https://just.systems).

## Configuration on the image

| What | Where |
|---|---|
| Umbriel compositor | `/etc/xdg/umbriel/config.toml` — system-wide default: key bindings, natural scrolling and tap-to-click, and an include of `~/.config/umbriel/noctalia.toml` (the colours Noctalia renders). Users can override it in `~/.config/umbriel/config.toml` |
| Terminal | `/etc/xdg/kitty/kitty.conf` — system-wide kitty configuration, ending with `~/.config/kitty/themes/noctalia.conf`. A user's `~/.config/kitty/kitty.conf` replaces it rather than layering on top |
| Command shell | `/etc/zsh/moonos.zsh` — the starship prompt, type-ahead completion, history settings and editing keys, for every account |
| Shell defaults | `/etc/skel/.zshrc` — copied into every new account; points at `/etc/zsh/moonos.zsh` |
| Prompt theme | `/usr/share/moonos/starship.toml` — used unless the account has a `~/.config/starship.toml` |
| Default shell | `/etc/default/useradd` — zsh for new accounts; the installer also sets zsh for accounts it creates |
| SSH agent | `/usr/lib/environment.d/60-ssh-auth-sock.conf` — `SSH_AUTH_SOCK=${XDG_RUNTIME_DIR}/gcr/ssh`; user unit `gcr-ssh-agent.socket` |
| Git defaults | `/etc/gitconfig` — default branch `main`, credential helper `libsecret` |
| Terminal variable | `/usr/lib/environment.d/95-terminal.conf` and `/etc/profile.d/terminal.sh` — set `TERMINAL=kitty` |
| Default applications | `/etc/xdg/mimeapps.list` — which application opens which file type |
| Default terminal | `/etc/xdg/xdg-terminals.list` — kitty, for applications that ask `xdg-terminal-exec` |
| Fonts | `/etc/fonts/conf.d/50-moonos-fonts.conf` — Mona Sans and Monaspace Neon NF as the `sans-serif` and `monospace` defaults; `/etc/dconf/db/local.d/00-moonos-fonts` — the same for GTK. A user's own gsettings override the GTK fonts; a user fontconfig rule has to use `binding="strong"` to override the generics |
| Shell defaults | `/etc/xdg/noctalia/00-moonos.toml` — default Noctalia palette, theme templates (kitty, btop, GTK 3/4, Qt 6, Luciole, Umbriel), greeter auto-sync, idle lock (10 min) and screen-off (11 min), DDC/CI brightness and the polkit agent, for every account; the user's own config and the settings UI override it |
| First-login setup | `/usr/libexec/moonos/user-setup` — run by `/usr/libexec/moonos/start-desktop` before Noctalia starts: seeds missing btop, micro, qt6ct and mpv settings and sets the Flatpak overrides once |
| Theme environment | `/etc/dconf/db/local.d/01-moonos-theme` (GTK: adw-gtk3-dark, Breeze icons, prefer dark); `/usr/lib/environment.d/93-qt-theme.conf` (`QT_QPA_PLATFORMTHEME=qt6ct`) |
| Login theme sync | `/usr/share/polkit-1/rules.d/49-moonos-greeter-sync.rules` — lets an active local `wheel` user run only `noctalia-greeter-apply-appearance` without a password |
| Cursor | `/usr/lib/environment.d/92-cursor.conf` — Adwaita, size 24 |
| moon helper | `/usr/bin/moon` and `/usr/share/moonos/just/` |
| Noctalia shell | `~/.config/noctalia/config.toml` — the shell reads every `*.toml` in that directory |
| Noctalia state | `~/.local/state/noctalia/settings.toml` — written by the settings UI, do not edit by hand |
| Wi-Fi backend | `/usr/lib/NetworkManager/conf.d/50-moonos-iwd.conf` — iwd; a file in `/etc/NetworkManager/conf.d/` overrides it |
| Login screen | `/etc/greetd/config.toml` — greetd starts the Noctalia greeter as the `greeter` account |
| Greeter settings | `/usr/share/moonos/greeter.toml` — seeded to `/var/lib/noctalia-greeter/greeter.toml` only when missing: 5-minute idle timeout and Adwaita cursor size 24. Existing installs: delete that file and reboot to pick up the new defaults |
| Greeter account | `greeter`, created by `systemd-sysusers` on every boot |
| Editor variables | `/usr/lib/environment.d/90-micro-editor.conf` and `/etc/profile.d/micro.sh` |
| Kernel module key | `/etc/pki/akmods/certs/akmods-ublue.der` — enrolled in the MOK on first boot |

Wi-Fi uses `iwd`. `wpa_supplicant` is installed as well, because
NetworkManager uses it for wired 802.1X.

## Known limitations

- **Any admin program can change the login screen's appearance.** Greeter
  auto-sync allows an active local `wheel` user to run the sync helper without
  a password, so any program running as that administrator can change the
  login screen's theme and display layout. A non-admin account may be asked
  for a password during theme sync.
- **User-scope Flatpaks arrive on the first login**, not at first boot. The
  file types that they handle — web pages, audio, video, office documents —
  have no application until then.
- **Accounts rebased from another image keep their login shell.** New
  accounts and accounts created by the ISO installer get zsh; an account that
  already existed before rebasing keeps bash until it runs `moon chsh` or
  `chsh -s /bin/zsh`. The prompt and the completion work in zsh either way.
- **Your own kitty or Umbriel config replaces the system one.** An account with
  its own `~/.config/kitty/kitty.conf` or `~/.config/umbriel/config.toml` that
  does not include the system file keeps its config: it misses the theme
  templates, the desktop key bindings, natural scrolling and the first-login
  setup. To opt back in, start the Umbriel config with
  `[include] files = ["/etc/xdg/umbriel/config.toml"]`, or include
  `/etc/xdg/kitty/kitty.conf` (or `~/.config/kitty/themes/noctalia.conf`) from
  the kitty config.
- **Theme switching only reaches some apps.** LibreWolf and mpv keep their
  own appearance, and Qt 5 apps stay unthemed; only Qt 6 is configured.
- **No NVIDIA driver.** The image ships the standard Mesa stack only.
- **No `nct6687d`.** Universal Blue builds that module in their `extra`
  bundle, which is not published for Fedora's mainline kernel, and Fedora
  only ships it as a source package that has to be compiled against the
  running kernel.
- **The kernel modules need a matching kernel.** They are prebuilt for one
  kernel at a time, so they are tied to the base image's kernel. A rebase
  brings the matching modules with it. When Universal Blue has not yet
  rebuilt the bundle for a new kernel or Fedora release, the build falls back
  to a recent dated base image up to 7 days old, so the kernel can lag behind
  `latest` briefly. Past 7 days the build fails, and the last good image
  stays current until Universal Blue rebuilds the bundle.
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
