"""Tests for scripts/resolve-base.py. No network access is used."""

import contextlib
import datetime
import importlib.util
import io
import json
import os
import pathlib
import sys
import tempfile
import unittest
import urllib.error
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "resolve-base.py"
BASE = "ghcr.io/blue-build/base-images/fedora-base"
AKMODS = "ghcr.io/ublue-os/akmods"
KERNEL_45 = "7.3.10-300.fc45.x86_64"
KERNEL_45_NEW = "7.3.11-300.fc45.x86_64"
KERNEL_46 = "7.4.0-300.fc46.x86_64"

RECIPE_TEXT = (
    "# keep this comment\n"
    f"base-image: {BASE}\n"
    "image-version: latest  # inline comment\n"
    "# trailing comment\n"
)


def read_raw(path):
    with open(path, encoding="utf-8", newline="") as handle:
        return handle.read()


def write_raw(path, text):
    with open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)


def load_module():
    spec = importlib.util.spec_from_file_location("resolve_base", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def labels(major, version, kernel):
    return {
        "ostree.linux": kernel,
        "org.opencontainers.image.version": f"{major}.{version}.0",
    }


class FakeResponse:
    def __init__(self, body, headers=None):
        self._body = body
        self.headers = headers or {}

    def read(self):
        return self._body

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False


class ResolverTests(unittest.TestCase):
    def setUp(self):
        self.module = load_module()
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.recipe = pathlib.Path(self.tempdir.name) / "recipe.yml"
        write_raw(self.recipe, RECIPE_TEXT)
        patcher = mock.patch.object(self.module, "RECIPE", self.recipe)
        patcher.start()
        self.addCleanup(patcher.stop)

    def run_main(self, argv=(), env=None):
        out, err = io.StringIO(), io.StringIO()
        code = 0
        environment = {"GITHUB_STEP_SUMMARY": ""}
        environment.update(env or {})
        with mock.patch.object(sys, "argv", ["resolve-base.py", *argv]), \
                mock.patch.dict(os.environ, environment), \
                contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(err):
            try:
                self.module.main()
            except SystemExit as error:
                code = error.code
        return code, out.getvalue(), err.getvalue()

    def test_latest_with_bundle_leaves_recipe_alone(self):
        now = datetime.datetime.now(datetime.timezone.utc)
        with mock.patch.object(
            self.module,
            "image_config",
            return_value=(labels("45", "20261226", KERNEL_45_NEW), now - datetime.timedelta(days=1)),
        ), mock.patch.object(self.module, "bundle_exists", return_value=True), \
                mock.patch.object(
                    self.module, "dated_tags", side_effect=AssertionError("dated_tags called")
                ):
            code, out, err = self.run_main(["--write"])
        self.assertEqual(code, 0, err)
        self.assertIn(f"{BASE}:latest", out)
        self.assertIn(KERNEL_45_NEW, out)
        self.assertEqual(read_raw(self.recipe), RECIPE_TEXT)

    def test_base_ahead_falls_back_with_warning_and_summary(self):
        now = datetime.datetime.now(datetime.timezone.utc)
        dated_created = now - datetime.timedelta(days=2)

        def fake_config(ref):
            if ref == f"{BASE}:latest":
                return labels("45", "20261226", KERNEL_45_NEW), now - datetime.timedelta(days=1)
            if ref == f"{BASE}:20261224":
                return labels("45", "20261224", KERNEL_45), dated_created
            raise AssertionError(ref)

        summary = pathlib.Path(self.tempdir.name) / "summary.md"
        seen_bundles = []

        def fake_bundle(ref):
            seen_bundles.append(ref)
            return ref == f"{AKMODS}:main-45-{KERNEL_45}"

        with mock.patch.object(self.module, "image_config", side_effect=fake_config), \
                mock.patch.object(self.module, "dated_tags", return_value=["20261224"]) as dated, \
                mock.patch.object(self.module, "bundle_exists", side_effect=fake_bundle):
            code, out, err = self.run_main(env={"GITHUB_STEP_SUMMARY": str(summary)})
        self.assertEqual(code, 0, err)
        self.assertIn(f"{BASE}:20261224", out)
        self.assertIn("::warning::", out)
        self.assertIn(f"{AKMODS}:main-45-{KERNEL_45}", seen_bundles)
        self.assertEqual(dated.call_count, 1)
        text = summary.read_text(encoding="utf-8")
        self.assertIn("## Base image fallback", text)
        for wanted in ("20261224", KERNEL_45, "2 days", KERNEL_45_NEW, "7"):
            self.assertIn(wanted, text)

    def test_bundle_ahead_keeps_latest(self):
        now = datetime.datetime.now(datetime.timezone.utc)
        seen_bundles = []

        def fake_bundle(ref):
            seen_bundles.append(ref)
            return True

        with mock.patch.object(
            self.module,
            "image_config",
            return_value=(labels("45", "20261226", KERNEL_45), now - datetime.timedelta(days=1)),
        ), mock.patch.object(self.module, "bundle_exists", side_effect=fake_bundle), \
                mock.patch.object(
                    self.module, "dated_tags", side_effect=AssertionError("dated_tags called")
                ):
            code, out, err = self.run_main()
        self.assertEqual(code, 0, err)
        self.assertIn(f"{BASE}:latest", out)
        self.assertEqual(seen_bundles, [f"{AKMODS}:main-45-{KERNEL_45}"])

    def test_new_fedora_major_uses_previous_major_in_bundle_tag(self):
        now = datetime.datetime.now(datetime.timezone.utc)

        def fake_config(ref):
            if ref == f"{BASE}:latest":
                return labels("46", "20261226", KERNEL_46), now - datetime.timedelta(days=1)
            if ref == f"{BASE}:20261225":
                return labels("45", "20261224", KERNEL_45), now - datetime.timedelta(days=2)
            raise AssertionError(ref)

        seen_bundles = []

        def fake_bundle(ref):
            seen_bundles.append(ref)
            return ref == f"{AKMODS}:main-45-{KERNEL_45}"

        with mock.patch.object(self.module, "image_config", side_effect=fake_config), \
                mock.patch.object(self.module, "dated_tags", return_value=["20261225"]), \
                mock.patch.object(self.module, "bundle_exists", side_effect=fake_bundle):
            code, out, err = self.run_main()
        self.assertEqual(code, 0, err)
        self.assertIn(f"{BASE}:20261225", out)
        self.assertIn(f"{AKMODS}:main-45-{KERNEL_45}", seen_bundles)

    def test_bundle_registry_500_retries_then_fails_without_older_base(self):
        now = datetime.datetime.now(datetime.timezone.utc)
        sleeps = []

        with mock.patch.object(
            self.module,
            "image_config",
            return_value=(labels("45", "20261226", KERNEL_45_NEW), now - datetime.timedelta(days=1)),
        ), mock.patch.object(self.module, "token_for", return_value="tok"), \
                mock.patch.object(
                    self.module.urllib.request,
                    "urlopen",
                    side_effect=urllib.error.HTTPError("https://ghcr.io/x", 500, "boom", None, None),
                ) as urlopen, \
                mock.patch.object(self.module.time, "sleep", side_effect=sleeps.append), \
                mock.patch.object(
                    self.module, "dated_tags", side_effect=AssertionError("older base tried")
                ):
            code, out, err = self.run_main()
        self.assertEqual(code, 1)
        self.assertEqual(urlopen.call_count, 3)
        self.assertEqual(sleeps, [5, 10])
        self.assertIn("error:", err)
        self.assertIn("500", err)

    def test_bundle_registry_404_is_not_retried(self):
        sleeps = []
        with mock.patch.object(self.module, "token_for", return_value="tok"), \
                mock.patch.object(
                    self.module.urllib.request,
                    "urlopen",
                    side_effect=urllib.error.HTTPError("https://ghcr.io/x", 404, "missing", None, None),
                ) as urlopen, \
                mock.patch.object(self.module.time, "sleep", side_effect=sleeps.append):
            exists = self.module.bundle_exists(f"{AKMODS}:main-45-{KERNEL_45}")
        self.assertFalse(exists)
        self.assertEqual(urlopen.call_count, 1)
        self.assertEqual(sleeps, [])

    def test_unusable_kernel_label_is_rejected(self):
        now = datetime.datetime.now(datetime.timezone.utc)
        for kernel in ("", f"{KERNEL_45}\n::error::injected"):
            with self.subTest(kernel=kernel), \
                    mock.patch.object(
                        self.module,
                        "image_config",
                        return_value=(labels("45", "20261226", kernel), now),
                    ), \
                    mock.patch.object(
                        self.module, "bundle_exists", side_effect=AssertionError("bundle checked")
                    ):
                code, out, err = self.run_main()
                self.assertEqual(code, 1)
                self.assertIn("usable", err)
                self.assertNotIn("::error::", out + err)

    def test_token_404_is_not_a_missing_bundle(self):
        with mock.patch.object(
            self.module.urllib.request,
            "urlopen",
            side_effect=urllib.error.HTTPError("https://ghcr.io/token", 404, "missing", None, None),
        ):
            with self.assertRaises(RuntimeError):
                self.module.bundle_exists(f"{AKMODS}:main-45-{KERNEL_45}")

    def test_fallback_age_limit(self):
        now = datetime.datetime(2026, 12, 28, 12, 0, tzinfo=datetime.timezone.utc)

        def setup(created):
            def fake_config(ref):
                if ref == f"{BASE}:latest":
                    return labels("45", "20261226", KERNEL_45_NEW), now - datetime.timedelta(days=1)
                if ref == f"{BASE}:20261220":
                    return labels("45", "20261220", KERNEL_45), created
                raise AssertionError(ref)

            def fake_bundle(ref):
                return ref == f"{AKMODS}:main-45-{KERNEL_45}"

            return (
                mock.patch.object(self.module, "image_config", side_effect=fake_config),
                mock.patch.object(self.module, "dated_tags", return_value=["20261220"]),
                mock.patch.object(self.module, "bundle_exists", side_effect=fake_bundle),
            )

        under = now - datetime.timedelta(days=7) + datetime.timedelta(seconds=1)
        p1, p2, p3 = setup(under)
        with p1, p2, p3, contextlib.redirect_stdout(io.StringIO()):
            tag, kernel, created, skipped = self.module.resolve(BASE, now)
        self.assertEqual(tag, "20261220")
        self.assertEqual(kernel, KERNEL_45)
        self.assertEqual(created, under)
        self.assertEqual(len(skipped), 1)

        over = now - datetime.timedelta(days=7) - datetime.timedelta(seconds=1)
        p1, p2, p3 = setup(over)
        with p1, p2, p3, contextlib.redirect_stdout(io.StringIO()), \
                contextlib.redirect_stderr(io.StringIO()) as err:
            with self.assertRaises(SystemExit) as caught:
                self.module.resolve(BASE, now)
        self.assertEqual(caught.exception.code, 1)
        self.assertIn("20261220", err.getvalue())
        self.assertIn("7-day", err.getvalue())

    def test_dated_tags_reads_every_page_and_filters(self):
        next_url = "https://ghcr.io/v2/blue-build/base-images/fedora-base/tags/list?n=1000&last=pr-12"
        first = FakeResponse(
            json.dumps(
                {"tags": ["20261224", "latest", "20261220", "gts-44", "-45", "pr-12"]}
            ).encode(),
            {"Link": f'<{next_url}>; rel="next"'},
        )
        second = FakeResponse(
            json.dumps({"tags": ["20261226", "pr-1", "20261220", "not-a-date"]}).encode()
        )
        urls = []

        def fake_urlopen(request, timeout=None):
            urls.append(request.full_url)
            return first if len(urls) == 1 else second

        with mock.patch.object(self.module, "token_for", return_value="tok"), \
                mock.patch.object(
                    self.module.urllib.request, "urlopen", side_effect=fake_urlopen
                ):
            tags = self.module.dated_tags(BASE)
        self.assertEqual(tags, ["20261226", "20261224", "20261220"])
        self.assertEqual(len(urls), 2)
        self.assertEqual(urls[1], next_url)

    def test_write_changes_only_value_and_keeps_comments_and_line_endings(self):
        original = (
            "# keep this comment\r\n"
            f"base-image: {BASE}\r\n"
            "image-version: latest  # inline comment\r\n"
            "# trailing comment\r\n"
        )
        expected = original.replace("image-version: latest", "image-version: 20261224")
        write_raw(self.recipe, original)
        now = datetime.datetime.now(datetime.timezone.utc)

        def fake_config(ref):
            if ref == f"{BASE}:latest":
                return labels("45", "20261226", KERNEL_45_NEW), now - datetime.timedelta(days=1)
            if ref == f"{BASE}:20261224":
                return labels("45", "20261224", KERNEL_45), now - datetime.timedelta(days=2)
            raise AssertionError(ref)

        def fake_bundle(ref):
            return ref == f"{AKMODS}:main-45-{KERNEL_45}"

        with mock.patch.object(self.module, "image_config", side_effect=fake_config), \
                mock.patch.object(self.module, "dated_tags", return_value=["20261224"]), \
                mock.patch.object(self.module, "bundle_exists", side_effect=fake_bundle):
            code, out, err = self.run_main(["--write"])
        self.assertEqual(code, 0, err)
        self.assertIn("recipes/recipe.yml modified; do not commit this change", out)
        self.assertEqual(read_raw(self.recipe), expected)

    def test_write_fails_on_zero_or_two_matches(self):
        now = datetime.datetime.now(datetime.timezone.utc)

        def fake_config(ref):
            if ref == f"{BASE}:latest":
                return labels("45", "20261226", KERNEL_45_NEW), now - datetime.timedelta(days=1)
            return labels("45", "20261224", KERNEL_45), now - datetime.timedelta(days=2)

        def fake_bundle(ref):
            return ref == f"{AKMODS}:main-45-{KERNEL_45}"

        cases = {
            "zero": f"{{base-image: {BASE}, image-version: latest}}\n",
            "two": (
                f"base-image: {BASE}\n"
                "image-version: latest\n"
                "image-version: latest\n"
            ),
        }
        for name, content in cases.items():
            with self.subTest(name=name):
                write_raw(self.recipe, content)
                with mock.patch.object(self.module, "image_config", side_effect=fake_config), \
                        mock.patch.object(self.module, "dated_tags", return_value=["20261224"]), \
                        mock.patch.object(self.module, "bundle_exists", side_effect=fake_bundle):
                    code, out, err = self.run_main(["--write"])
                self.assertEqual(code, 1)
                self.assertIn("expected exactly one image-version line", err)
                self.assertEqual(read_raw(self.recipe), content)

    def test_pinned_recipe_is_rejected(self):
        content = f"base-image: {BASE}\nimage-version: 20261224\n"
        write_raw(self.recipe, content)
        with mock.patch.object(
            self.module, "image_config", side_effect=AssertionError("network used")
        ):
            code, out, err = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("20261224", err)
        self.assertIn("latest", err)
        self.assertEqual(read_raw(self.recipe), content)

    def test_image_config_parses_top_level_created_with_nine_digits(self):
        manifest = FakeResponse(json.dumps({"config": {"digest": "sha256:cfg"}}).encode())
        config = FakeResponse(
            json.dumps(
                {
                    "created": "2026-12-24T12:34:56.123456789Z",
                    "history": [{"created": "1970-01-01T00:00:00Z"}],
                    "config": {"Labels": {"ostree.linux": KERNEL_45}},
                }
            ).encode()
        )
        responses = [manifest, config]
        with mock.patch.object(self.module, "token_for", return_value="tok"), \
                mock.patch.object(
                    self.module.urllib.request,
                    "urlopen",
                    side_effect=lambda *args, **kwargs: responses.pop(0),
                ):
            got_labels, created = self.module.image_config(f"{BASE}:latest")
        self.assertEqual(got_labels, {"ostree.linux": KERNEL_45})
        self.assertEqual(
            created,
            datetime.datetime(2026, 12, 24, 12, 34, 56, 123456, tzinfo=datetime.timezone.utc),
        )

    def test_image_config_rejects_missing_or_bad_created(self):
        for created in (None, "not a date"):
            with self.subTest(created=created):
                manifest = FakeResponse(json.dumps({"config": {"digest": "sha256:cfg"}}).encode())
                payload = {"config": {"Labels": {}}}
                if created is not None:
                    payload["created"] = created
                config = FakeResponse(json.dumps(payload).encode())
                responses = [manifest, config]
                with mock.patch.object(self.module, "token_for", return_value="tok"), \
                        mock.patch.object(
                            self.module.urllib.request,
                            "urlopen",
                            side_effect=lambda *args, **kwargs: responses.pop(0),
                        ):
                    with self.assertRaises(RuntimeError):
                        self.module.image_config(f"{BASE}:latest")


if __name__ == "__main__":
    unittest.main()
