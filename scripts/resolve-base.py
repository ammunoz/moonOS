#!/usr/bin/env python3
"""Pick a base image whose kernel has a matching Universal Blue akmods bundle.

The base image and Universal Blue's akmods bundle are published
independently, so the bundle can lag behind the base image's kernel (or the
base image can be older than the moving bundle). This resolver starts at
`latest` and falls back to the newest dated base tag whose exact kernel has a
bundle in `ghcr.io/ublue-os/akmods`:

    main-<fedora major>-<kernel version>-<kernel release>.<arch>

A fallback base image may be at most 7 days old. With `--write`, the
`image-version` value in `recipes/recipe.yml` is rewritten in place for the
CI workspace; the committed recipe stays on `latest`.

Needs PyYAML, which the GitHub runner image ships.

Exits 0 when a base image with a matching bundle is found, 1 otherwise.
"""

import argparse
import datetime
import http.client
import json
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import yaml

MANIFEST_ACCEPT = ", ".join(
    [
        "application/vnd.oci.image.index.v1+json",
        "application/vnd.docker.distribution.manifest.list.v2+json",
        "application/vnd.oci.image.manifest.v1+json",
        "application/vnd.docker.distribution.manifest.v2+json",
    ]
)

TOKEN_ENDPOINTS = {
    "ghcr.io": "https://ghcr.io/token?scope=repository:{repo}:pull&service=ghcr.io",
    "quay.io": "https://quay.io/v2/auth?service=quay.io&scope=repository:{repo}:pull",
}

ROOT = pathlib.Path(__file__).resolve().parents[1]
RECIPE = ROOT / "recipes" / "recipe.yml"

AKMODS_REPOSITORY = "ghcr.io/ublue-os/akmods"
KERNEL_LABEL = "ostree.linux"
VERSION_LABEL = "org.opencontainers.image.version"

MAX_FALLBACK_AGE = datetime.timedelta(days=7)
ATTEMPTS = 3
DATED_TAG = re.compile(r"\d{8}")
# Also keeps odd label text out of URLs and GitHub workflow commands.
KERNEL_RELEASE = re.compile(r"[A-Za-z0-9._+~-]+")
VERSION_LINE = re.compile(r"^(image-version:[ \t]*)([^\s#]+)", re.MULTILINE)


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(1)


def split_ref(ref):
    """Split "ghcr.io/owner/name:tag" into ("ghcr.io", "owner/name", "tag")."""
    registry, _, rest = ref.partition("/")
    if ":" in rest.rsplit("/", 1)[-1]:
        repo, _, tag = rest.rpartition(":")
    else:
        repo, tag = rest, "latest"
    return registry, repo, tag


def fetch(url, token=None, accept=None):
    """Return (body, headers). Retries everything except a 404."""
    headers = {}
    if token:
        headers["Authorization"] = "Bearer " + token
    if accept:
        headers["Accept"] = accept
    request = urllib.request.Request(url, headers=headers)
    for attempt in range(1, ATTEMPTS + 1):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return response.read(), response.headers
        except (OSError, http.client.HTTPException) as error:
            missing = isinstance(error, urllib.error.HTTPError) and error.code == 404
            if missing or attempt == ATTEMPTS:
                raise
            time.sleep(5 * attempt)


def token_for(registry, repo):
    template = TOKEN_ENDPOINTS.get(registry)
    if not template:
        return None
    body, _ = fetch(template.format(repo=repo))
    payload = json.loads(body)
    return payload.get("token") or payload.get("access_token")


def parse_created(value, ref):
    """Parse the image config's top-level created date into an aware datetime."""
    if not isinstance(value, str):
        raise RuntimeError(f"{ref} has no usable creation date: {value!r}")
    try:
        created = datetime.datetime.fromisoformat(value)
    except ValueError:
        trimmed = re.sub(r"(\.\d{6})\d+", r"\1", value)
        try:
            created = datetime.datetime.fromisoformat(trimmed)
        except ValueError as error:
            raise RuntimeError(f"{ref} has a bad creation date: {value!r}") from error
    if created.tzinfo is None:
        raise RuntimeError(f"{ref} has a creation date without a time zone: {value!r}")
    return created


def image_config(ref):
    """Return (labels, created) of an image, without downloading any layers."""
    registry, repo, tag = split_ref(ref)
    try:
        token = token_for(registry, repo)
        base = f"https://{registry}/v2/{repo}"

        body, _ = fetch(f"{base}/manifests/{tag}", token, MANIFEST_ACCEPT)
        manifest = json.loads(body)
        if "manifests" in manifest:
            chosen = None
            for entry in manifest["manifests"]:
                platform = entry.get("platform") or {}
                if platform.get("os") == "linux" and platform.get("architecture") == "amd64":
                    chosen = entry
                    break
            if chosen is None:
                raise RuntimeError(f"no linux/amd64 manifest in {ref}")
            body, _ = fetch(f"{base}/manifests/{chosen['digest']}", token, MANIFEST_ACCEPT)
            manifest = json.loads(body)

        body, _ = fetch(f"{base}/blobs/{manifest['config']['digest']}", token)
        config = json.loads(body)
    except (OSError, http.client.HTTPException) as error:
        raise RuntimeError(f"could not read {ref}: {error}") from error
    except (KeyError, ValueError) as error:
        raise RuntimeError(f"unexpected registry response for {ref}: {error}") from error

    labels = (config.get("config") or {}).get("Labels") or {}
    # The config's top-level `created` is the image build date; `history`
    # entries carry 1970 dates and must not be used.
    return labels, parse_created(config.get("created"), ref)


def dated_tags(base_image):
    """All YYYYMMDD tags, newest first. Reads every page: the order is not guaranteed."""
    registry, repo, _ = split_ref(base_image)
    url = f"https://{registry}/v2/{repo}/tags/list?n=1000"
    tags = set()
    try:
        token = token_for(registry, repo)
        while url:
            body, headers = fetch(url, token)
            payload = json.loads(body)
            tags.update(payload.get("tags") or [])
            link = headers.get("Link") or ""
            match = re.search(r'<([^>]+)>\s*;\s*rel="?next"?', link)
            url = urllib.parse.urljoin(url, match.group(1)) if match else None
    except (OSError, http.client.HTTPException, KeyError, ValueError) as error:
        raise RuntimeError(f"could not list tags for {base_image}: {error}") from error
    return sorted(
        (tag for tag in tags if isinstance(tag, str) and DATED_TAG.fullmatch(tag)),
        reverse=True,
    )


def bundle_exists(ref):
    """False only on a 404. Any other error raises, so it never looks like a missing bundle."""
    registry, repo, tag = split_ref(ref)
    try:
        # Outside the block below: a 404 from the token endpoint is not a missing bundle.
        token = token_for(registry, repo)
    except (OSError, http.client.HTTPException, ValueError) as error:
        raise RuntimeError(f"could not get a token for {ref}: {error}") from error
    try:
        fetch(f"https://{registry}/v2/{repo}/manifests/{tag}", token, MANIFEST_ACCEPT)
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return False
        raise RuntimeError(f"could not read {ref}: {error}") from error
    except (OSError, http.client.HTTPException) as error:
        raise RuntimeError(f"could not read {ref}: {error}") from error
    return True


def candidates(base_image):
    """latest first; the tag list is only fetched when latest has no bundle."""
    yield "latest"
    yield from dated_tags(base_image)


def resolve(base_image, now):
    """Return (tag, kernel, created, skipped)."""
    skipped = []
    latest_kernel = None
    for tag in candidates(base_image):
        ref = f"{base_image}:{tag}"
        labels, created = image_config(ref)
        kernel = labels.get(KERNEL_LABEL, "")
        major = labels.get(VERSION_LABEL, "").split(".")[0]
        if not KERNEL_RELEASE.fullmatch(kernel) or not major.isdigit():
            fail(f"{ref} does not carry usable {KERNEL_LABEL} and {VERSION_LABEL} labels")
        if tag == "latest":
            latest_kernel = kernel
        elif now - created > MAX_FALLBACK_AGE:
            fail(
                f"{ref} was built {created:%Y-%m-%d}, older than the "
                f"{MAX_FALLBACK_AGE.days}-day limit for a fallback base image "
                f"(latest has kernel {latest_kernel})"
            )
        # Same tag format as modules/kernel-modules/kernel-modules.sh.
        bundle = f"{AKMODS_REPOSITORY}:main-{major}-{kernel}"
        if bundle_exists(bundle):
            return tag, kernel, created, skipped
        print(f"skipping {ref}: no {bundle}")
        skipped.append((ref, kernel))
    fail("no base image has a matching kernel module bundle")


def load_recipe(path):
    with open(path, encoding="utf-8") as handle:
        recipe = yaml.safe_load(handle)
    if not isinstance(recipe, dict):
        fail(f"{path} is not a YAML mapping")
    return recipe


def main():
    parser = argparse.ArgumentParser(
        description="Pick a base image whose kernel has a matching akmods bundle."
    )
    parser.add_argument(
        "--write",
        action="store_true",
        help="rewrite image-version in recipes/recipe.yml if a fallback is chosen",
    )
    args = parser.parse_args()

    if not RECIPE.is_file():
        fail(f"{RECIPE} not found")

    recipe = load_recipe(RECIPE)
    base_image = recipe.get("base-image")
    image_version = recipe.get("image-version")
    if not base_image or not image_version:
        fail("could not read base-image and image-version from the recipe")
    if image_version != "latest":
        fail(
            f"image-version in {RECIPE} is {image_version!r}, not latest; "
            "the resolver only works from latest. Restore it to latest."
        )

    now = datetime.datetime.now(datetime.timezone.utc)
    try:
        tag, kernel, created, skipped = resolve(base_image, now)
    except RuntimeError as error:
        fail(str(error))

    age = (now - created).days
    print(f"base image: {base_image}:{tag}")
    print(f"kernel:     {kernel}")
    print(f"built:      {created:%Y-%m-%d} ({age} days ago)")

    if skipped:
        latest_kernel = skipped[0][1]
        message = (
            f"falling back to {base_image}:{tag} (kernel {kernel}, built "
            f"{created:%Y-%m-%d}, {age} days old) because latest has kernel "
            f"{latest_kernel} with no matching bundle; fallback limit is "
            f"{MAX_FALLBACK_AGE.days} days"
        )
        print(f"::warning::{message}")
        summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary_path:
            with open(summary_path, "a", encoding="utf-8") as handle:
                handle.write(f"## Base image fallback\n\n{message}.\n")
    elif tag == "latest" and now - created > MAX_FALLBACK_AGE:
        print(
            "::warning::base image latest is older than "
            f"{MAX_FALLBACK_AGE.days} days (built {created:%Y-%m-%d}); "
            "BlueBuild may have stopped publishing"
        )

    if args.write and skipped:
        with open(RECIPE, encoding="utf-8", newline="") as handle:
            text = handle.read()
        updated, count = VERSION_LINE.subn(lambda match: match.group(1) + tag, text)
        if count != 1:
            fail(f"expected exactly one image-version line in {RECIPE}, found {count}")
        with open(RECIPE, "w", encoding="utf-8", newline="") as handle:
            handle.write(updated)
        print("recipes/recipe.yml modified; do not commit this change")


if __name__ == "__main__":
    main()
