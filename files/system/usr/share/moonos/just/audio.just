# Audio helpers: MPD's output and listening sessions.

# switch MPD between PipeWire and direct ALSA output to a USB DAC: on, off or status
# (card is a /proc/asound card number; only needed when there is more than one)
[group('audio')]
audio-direct action="status" card="":
    #!/usr/bin/bash
    set -euo pipefail
    conf="${XDG_CONFIG_HOME:-$HOME/.config}/mpd/moonos-direct.conf"
    main="$(dirname "$conf")/mpd.conf"
    systemctl --user start mpd.service
    wait_mpd() { for _ in {1..20}; do mpc -q status >/dev/null 2>&1 && return 0; sleep 0.5; done; echo "MPD is not answering. See 'journalctl --user -u mpd'." >&2; exit 1; }
    pipewire() { mpc -q disable Direct >/dev/null 2>&1 || true; mpc -q enable PipeWire >/dev/null; }
    wait_mpd
    case "$1" in
    status)
        mpc outputs
        ;;
    off)
        pipewire
        echo "MPD now outputs through PipeWire."
        ;;
    on)
        grep -qE '^[[:space:]]*include_optional[[:space:]]+"moonos-direct\.conf"' "$main" 2>/dev/null || {
            echo "Add this line to $main, then run this again: include_optional \"moonos-direct.conf\"" >&2; exit 1; }
        cards=()
        for d in /proc/asound/card[0-9]*; do
            # USB cards with a playback device (skips webcams and microphones)
            [[ -e "$d/usbid" ]] && compgen -G "$d/pcm*p" >/dev/null && cards+=("${d##*/card}")
        done
        [[ ${#cards[@]} -gt 0 ]] || { echo "No USB audio output found." >&2; exit 1; }
        n="${2:-${cards[0]}}"
        if [[ -z "$2" && ${#cards[@]} -gt 1 ]]; then
            for c in "${cards[@]}"; do echo "  $c) $(cat "/proc/asound/card$c/id")"; done
            read -r -p "Card number: " n
        fi
        [[ " ${cards[*]} " == *" $n "* ]] || { echo "Not a USB audio output: $n" >&2; exit 1; }
        id="$(cat "/proc/asound/card$n/id")"
        new="$(printf 'audio_output {\n    type          "alsa"\n    name          "Direct"\n    device        "hw:CARD=%s"\n    mixer_type    "none"\n    auto_resample "no"\n    auto_format   "no"\n    auto_channels "no"\n    enabled       "no"\n}' "$id")"
        if [[ "$new" != "$(cat "$conf" 2>/dev/null)" ]]; then
            printf '%s\n' "$new" >"$conf"
            systemctl --user restart mpd.service
            wait_mpd
        fi
        mpc -q disable PipeWire >/dev/null
        # PipeWire closes an idle device after a few seconds; a status other
        # than "closed" means another app is still holding it
        busy() {
            shopt -s nullglob
            local st=(/proc/asound/card"$n"/pcm*p/sub*/status)
            shopt -u nullglob
            (( ${#st[@]} )) || return 0
            grep -qsv '^closed' "${st[@]}"
        }
        if ! mpc outputs | grep -q '(Direct) is enabled'; then
            for _ in {1..20}; do busy || break; sleep 0.5; done
            if busy; then
                pipewire
                echo "$id is in use by another app. Stayed on PipeWire." >&2
                exit 1
            fi
            mpc -q enable Direct >/dev/null
        fi
        echo "MPD now outputs directly to $id; press play if it paused. 'moon audio-direct off' to undo."
        ;;
    *)
        echo "Use: moon audio-direct on|off|status" >&2
        exit 1
        ;;
    esac

# listening session with sole use of the USB DAC: start, stop or preset
[group('audio')]
listen *args:
    /usr/libexec/moonos/listen "$@"
