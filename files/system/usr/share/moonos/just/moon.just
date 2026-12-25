# moonOS helper recipes. Run them with `moon <recipe>`; `moon` alone lists them.

set positional-arguments

# list the recipes
_default:
    @just --justfile {{ justfile() }} --list --unsorted

import "account.just"
import "system.just"
import "bundles.just"
import "config.just"
import "audio.just"
