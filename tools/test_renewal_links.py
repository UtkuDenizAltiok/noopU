"""Synthetic public URLs and temporary files. Run python3.12 -I dist/tools/test_renewal_links.py."""

import contextlib
import importlib.util
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("links", Path(__file__).with_name("renewal-links.py"))
links = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(links)


class RenewalLinks(unittest.TestCase):
    def setUp(self):
        folder = self.enterContext(tempfile.TemporaryDirectory())
        self.enterContext(contextlib.chdir(folder))
        self.enterContext(contextlib.redirect_stdout(io.StringIO()))
        self.base = links.RAW + links.NEW + "/main/"
        self.legacy = links.HOME + links.OLD + links.FILES
        self.old_source = links.RAW + links.OLD + "/main/altstore-source.json"
        self.urls = {}
        self.redirects = {}
        self.images = ["icon.png"] + ["docs/assets/noopu/" + name + ".png" for name in
                                      ("today", "sleep", "charge", "health", "stress", "trends", "hero", "social")]
        self.guides = ("README.md", "docs/INSTALL.md", "docs/HARDWARE.md", "docs/READINGS.md",
                       "docs/PRIVACY_SECURITY.md", "SECURITY.md", "SUPPORT.md", "docs/releases/testing.md",
                       "docs/releases/v1.2.3.md")
        for path in [*self.images, *self.guides]:
            local = Path(path)
            local.parent.mkdir(parents=True, exist_ok=True)
            local.write_bytes(path.encode())
            self.urls[self.base + path] = local.read_bytes()
        shots = [self.base + image for image in self.images[1:-2]]
        icon = self.base + self.images[0]
        self.feed = dict(sourceURL=self.base + "altstore-source.json", iconURL=icon, apps=[
            dict(iconURL=icon, version="1.2.3", screenshots=[dict(imageURL=url) for url in shots], screenshotURLs=shots)
        ])
        self.write_feed()
        for slug in (links.NEW, links.OLD):
            for page in ("", links.RELEASE):
                src = links.HOME + slug + page
                self.urls[src] = b"page"
                self.redirects[src] = links.HOME + links.NEW + page
        self.packages = Path(folder) / "packages"
        self.packages.mkdir()
        for name in ("NOOP-ios-unsigned-v1.2.3.ipa", "NOOP-macos-v1.2.3.zip",
                     "NOOP-android-v1.2.3.apk", "NOOP-android-debug-v1.2.3.apk", "lift-log-program-template.xlsx"):
            (self.packages / name).write_bytes(name.encode())
            self.urls[self.legacy + name] = name.encode()
        self.fetch = self.enterContext(patch.object(links, "fetch", side_effect=self.respond))

    def write_feed(self):
        body = json.dumps(self.feed).encode()
        Path("altstore-source.json").write_bytes(body)
        self.urls[self.base + "altstore-source.json"] = body
        self.urls[self.old_source] = body

    def respond(self, url, target):
        target.write_bytes(self.urls[url])
        return self.redirects.get(url, url)

    def test_readme_screens_even_when_not_in_the_install_feed(self):
        page = Path("README.md")
        picture = Path("docs/assets/noopu/simple-today.png")
        picture.write_bytes(b"new capture")
        page.write_text(f'<a href="{picture}"><img src="{picture}"></a>')
        self.urls[self.base + "README.md"] = page.read_bytes()
        self.urls[self.base + str(picture)] = b"old capture"
        with self.assertRaisesRegex(SystemExit, "simple-today.png"):
            links.run(self.packages)

    def test_routes_and_bodies(self):
        links.run(self.packages)
        self.assertEqual(set(self.urls), {call.args[0] for call in self.fetch.call_args_list})

    def test_stale_or_incorrect_content(self):
        for url in (self.old_source, self.base + self.images[3], self.legacy + "NOOP-ios-unsigned-v1.2.3.ipa"):
            with self.subTest(url=url), patch.dict(self.urls, {url: b"old"}):
                with self.assertRaisesRegex(SystemExit, "content differs"):
                    links.run(self.packages)

    def test_stale_guide(self):
        for page in self.guides:
            with self.subTest(page=page), patch.dict(self.urls, {self.base + page: b"old guide"}):
                with self.assertRaisesRegex(SystemExit, "content differs for " + page):
                    links.run(self.packages)

    def test_version_cannot_supply_a_path(self):
        self.feed["apps"][0]["version"] = "1.2/../other"
        self.write_feed()
        with self.assertRaisesRegex(SystemExit, "version"):
            links.run(self.packages)
        self.fetch.assert_not_called()

    def test_wrong_repository(self):
        self.redirects[links.HOME + links.OLD] = links.HOME + "other"
        with self.assertRaisesRegex(SystemExit, "redirect"):
            links.run(self.packages)

    def test_unexpected_host_rejected(self):
        self.feed["apps"][0]["screenshotURLs"][0] = "https://example.invalid/screenshot.png"
        self.feed["apps"][0]["screenshots"][0]["imageURL"] = "https://example.invalid/screenshot.png"
        self.write_feed()
        with self.assertRaisesRegex(SystemExit, "gallery URL"):
            links.run(self.packages)


if __name__ == "__main__":
    unittest.main()
