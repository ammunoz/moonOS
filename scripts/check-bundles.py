#!/usr/bin/env python3
"""Check the app bundles against each other and against the recipe.

`moon install <bundle>` reads the lists in
files/system/usr/share/moonos/bundles/. `moon remove` keeps every app that
defaults.list or another bundle names, so the lists have to stay
consistent:

- every app is in at most one bundle,
- no bundle app is also a default Flatpak from the recipe,
- defaults.list names exactly the recipe's default Flatpaks (every scope).

Needs PyYAML, which the GitHub runner image ships.

Exits 0 when the lists are consistent, 1 otherwise.
"""

import pathlib
import sys

import yaml

ROOT = pathlib.Path(__file__).resolve().parent.parent
RECIPE = ROOT / "recipes" / "recipe.yml"
BUNDLES = ROOT / "files" / "system" / "usr" / "share" / "moonos" / "bundles"


def read_list(path):
    """App IDs in a list file, without comments, blank lines or //branch."""
    apps = []
    for line in path.read_text().splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            apps.append(line.split("//", 1)[0])
    return apps


def recipe_defaults():
    recipe = yaml.safe_load(RECIPE.read_text())
    apps = set()
    for module in recipe["modules"]:
        if module.get("type") == "default-flatpaks":
            for config in module.get("configurations", []):
                apps.update(app.split("//", 1)[0] for app in config.get("install", []))
    return apps


def main():
    errors = []
    defaults = recipe_defaults()
    seen = {}
    for path in sorted(BUNDLES.glob("*.list")):
        name = path.stem
        apps = read_list(path)
        if name == "defaults":
            listed = set(apps)
            for app in sorted(defaults - listed):
                errors.append(f"defaults.list is missing the recipe default {app}")
            for app in sorted(listed - defaults):
                errors.append(f"defaults.list names {app}, which the recipe does not install")
            continue
        for app in apps:
            if app in defaults:
                errors.append(f"{app} is in bundle {name} and is a recipe default")
            if app in seen:
                errors.append(f"{app} is in both bundle {seen[app]} and bundle {name}")
            seen.setdefault(app, name)

    for error in errors:
        print(f"ERROR: {error}", file=sys.stderr)
    if errors:
        return 1
    print(f"{len(seen)} bundle apps and {len(defaults)} defaults are consistent.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
