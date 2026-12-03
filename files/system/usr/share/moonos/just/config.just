# drop this account's own default-application choices, so the moonOS ones apply again
[group('config')]
defaults:
    #!/usr/bin/bash
    set -euo pipefail
    file="${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list"
    if [[ -f "$file" ]]; then
        mv --backup=numbered "$file" "$file.moonos.bak"
        echo "Moved $file to $file.moonos.bak; the moonOS defaults apply again."
    else
        echo "No $file; the moonOS defaults already apply."
    fi
