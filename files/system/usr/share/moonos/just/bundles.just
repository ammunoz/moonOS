# App bundles: groups of Flathub apps listed in /usr/share/moonos/bundles,
# installed for this account only. defaults.list there is not a bundle; it
# names the apps every account gets, which `moon remove` keeps.

# list the bundles and their apps; * marks installed apps
[group('bundles')]
bundles:
    #!/usr/bin/bash
    set -euo pipefail
    dir=/usr/share/moonos/bundles
    installed="$(flatpak list --user --columns=application)"
    for list in "$dir"/*.list; do
        name="$(basename "$list" .list)"
        [[ "$name" == defaults ]] && continue
        echo "$name"
        grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$list" | while read -r app; do
            if grep -qxF "${app%%//*}" <<<"$installed"; then
                echo "  * $app"
            else
                echo "    $app"
            fi
        done
    done

# install a bundle for this account ('all' for every bundle; add -y to skip the question)
[group('bundles')]
install bundle *flags:
    #!/usr/bin/bash
    set -euo pipefail
    dir=/usr/share/moonos/bundles
    mapfile -t names < <(for f in "$dir"/*.list; do n="$(basename "$f" .list)"; [[ "$n" == defaults ]] || echo "$n"; done)
    # a bundle name, never a path
    [[ "$1" =~ ^[[:alnum:]_-]+$ ]] || { echo "Not a bundle name: $1" >&2; exit 1; }
    if [[ "$1" == all ]]; then
        targets=("${names[@]}")
    elif [[ "$1" != defaults && -f "$dir/$1.list" ]]; then
        targets=("$1")
    else
        echo "No bundle called '$1'. Bundles: ${names[*]} (or all)." >&2
        exit 1
    fi
    mapfile -t apps < <(for t in "${targets[@]}"; do grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$dir/$t.list"; done)
    if [[ "$1" == all && "${2:-}" != -y ]]; then
        read -r -p "Install ${#apps[@]} apps from ${#targets[@]} bundles? [y/N] " answer
        [[ "$answer" == [yY]* ]] || exit 0
    fi
    flatpak install --user --noninteractive flathub "${apps[@]}"
    if [[ " ${targets[*]} " == *" media "* ]]; then
        apps_dir="$HOME/.local/share/applications"
        mkdir -p "$apps_dir"
        printf '%s\n' \
            '[Desktop Entry]' \
            'Type=Application' \
            'Name=spotatui' \
            'GenericName=Music Player' \
            'Comment=Play your Spotify music library' \
            'Exec=kitty --title spotatui -e /usr/bin/spotatui' \
            'Icon=multimedia-audio-player' \
            'Terminal=false' \
            'Categories=AudioVideo;Audio;Player;' > "$apps_dir/moonos-spotatui.desktop"
        update-desktop-database "$apps_dir" 2>/dev/null || true
    fi

# remove a bundle's apps from this account ('all' for every bundle); apps another bundle or the defaults list are kept
[group('bundles')]
remove bundle:
    #!/usr/bin/bash
    set -euo pipefail
    dir=/usr/share/moonos/bundles
    strip() { grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$@" | sed 's|//.*||'; }
    # a bundle name, never a path
    [[ "$1" =~ ^[[:alnum:]_-]+$ ]] || { echo "Not a bundle name: $1" >&2; exit 1; }
    if [[ "$1" == all ]]; then
        targets=()
        for f in "$dir"/*.list; do n="$(basename "$f" .list)"; [[ "$n" == defaults ]] || targets+=("$n"); done
    elif [[ "$1" != defaults && -f "$dir/$1.list" ]]; then
        targets=("$1")
    else
        echo "No bundle called '$1'. See 'moon bundles'." >&2
        exit 1
    fi
    # keep the defaults and anything another bundle still lists
    protected="$(strip "$dir/defaults.list"
        for f in "$dir"/*.list; do
            n="$(basename "$f" .list)"
            [[ "$n" == defaults || " ${targets[*]} " == *" $n "* ]] || strip "$f"
        done)"
    installed="$(flatpak list --user --columns=application)"
    remove=()
    for t in "${targets[@]}"; do
        while read -r app; do
            grep -qxF "$app" <<<"$protected" && continue
            grep -qxF "$app" <<<"$installed" && remove+=("$app")
        done < <(strip "$dir/$t.list")
    done
    if [[ " ${targets[*]} " == *" media "* ]]; then
        apps_dir="$HOME/.local/share/applications"
        rm -f "$apps_dir/moonos-spotatui.desktop"
        update-desktop-database "$apps_dir" 2>/dev/null || true
    fi
    if [[ ${#remove[@]} -eq 0 ]]; then
        echo "Nothing to remove."
        exit 0
    fi
    flatpak uninstall --user --noninteractive "${remove[@]}"
