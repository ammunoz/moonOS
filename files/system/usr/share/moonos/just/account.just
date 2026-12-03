# make zsh (or another shell) the login shell of this account
[group('account')]
chsh shell="zsh":
    #!/usr/bin/bash
    set -euo pipefail
    target="$(command -v "$1")" || { echo "No shell called $1 is installed." >&2; exit 1; }
    current="$(getent passwd "$USER" | cut -d: -f7)"
    if [[ "$current" == "$target" ]]; then
        echo "$target is already the login shell."
        exit 0
    fi
    chsh -s "$target"
    echo "Login shell set to $target. It takes effect at the next login."

# install the default Flatpaks for this account now, instead of waiting for the next login
[group('account')]
flatpaks:
    #!/usr/bin/bash
    set -euo pipefail
    if ! command -v bluebuild-flatpak-manager >/dev/null; then
        echo "bluebuild-flatpak-manager is missing; this image has no default Flatpak setup." >&2
        exit 1
    fi
    bluebuild-flatpak-manager apply user
