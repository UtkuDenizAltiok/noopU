"""Offline consistency checks for noopU's downloads, screenshots and reader guides."""
from functools import lru_cache
import json
from pathlib import Path
import plistlib
import re
import struct
import unicodedata
import unittest
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[1]
SITE = "https://github.com/UtkuDenizAltiok/noopU"
RAW = "https://raw.githubusercontent.com/UtkuDenizAltiok/noopU/main/"
DOWNLOAD = SITE + "/releases/download/testing-latest/"
GALLERY = "docs/assets/noopu/"
IGNORED = {"CHANGELOG.md", "AGENTS.override.md", "CLAUDE.local.md", "GEMINI.local.md"}


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def guides():
    yield from (p for p in sorted(ROOT.glob("*.md")) if p.name not in IGNORED)
    yield from sorted((ROOT / "docs").glob("*.md"))
    for path in ("docs/releases/testing.md", "docs/releases/v13.0.0.md", "android/README.md",
                 "marketing/archive/noop/README.md", "docs/archive/noop/README.md",
                 ".github/PULL_REQUEST_TEMPLATE.md", ".github/ISSUE_TEMPLATE/feature_request.md"):
        yield ROOT / path


@lru_cache(maxsize=None)
def anchors(path):
    source = read(path)
    ids = set(re.findall(r'(?:name|id)="([^"]+)"', source))
    for title in re.findall(r'^#{1,6}\s+(.*)', source, re.M):
        title = re.sub(r'\[([^\]]+)\]\([^)]*\)', r'\1', title).lower().strip()
        title = re.sub(r'<[^>]+>', '', title)
        slug = ''.join(c for c in title if c in "_- " or unicodedata.category(c)[0] in "LMN")
        ids.add(slug.replace(' ', '-'))
    return ids


def png_size(path):
    with (ROOT / path).open("rb") as image:
        header = image.read(24)
    if header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        raise ValueError(f"Expected a PNG at {path}")
    return struct.unpack(">II", header[-8:])


class PresentationTests(unittest.TestCase):
    def test_check_in_action_has_a_presenter_in_each_apple_window(self):
        for path in ("Strand/App/ContentView.swift", "StrandiOS/App/RootTabView.swift"):
            with self.subTest(path=path):
                self.assertEqual(read(path).count(".offersMorningCheckIn()"), 1)

    def test_guide_links(self):
        broken = []
        for path in guides():
            for line, text in enumerate(read(path).splitlines(), 1):
                for markdown, html in re.findall(r'\[[^\]\n]*\]\(([^\s\)]*)\)|(?:href|src)="([^"]+)"', text):
                    link = markdown or html
                    url = urlsplit(link)
                    if not link or url.scheme or url.netloc:
                        continue
                    target = (path.parent / unquote(url.path)).resolve() if url.path else path
                    if not target.is_relative_to(ROOT) or not target.exists():
                        broken.append(f"{path.relative_to(ROOT)}:{line} missing {link}")
                    elif url.fragment and target.suffix == ".md" and unquote(url.fragment) not in anchors(target):
                        broken.append(f"{path.relative_to(ROOT)}:{line} unknown section {link}")
        self.assertFalse(broken, "\n".join(broken))

    def test_public_downloads(self):
        project = read("project.yml")
        version = re.search(r'MARKETING_VERSION: "(\d+\.\d+\.\d+)"', project)[1]
        iphone = re.search(r'CURRENT_PROJECT_VERSION: "(\d+)"', project)[1]
        android = re.search(r'versionCode = (\d+)', read("android/app/build.gradle.kts"))[1]
        mac = plistlib.loads((ROOT / "Strand/Resources/Info.plist").read_bytes())["CFBundleVersion"]
        ipa = DOWNLOAD + f"NOOP-ios-unsigned-v{version}.ipa"
        files = {ipa, DOWNLOAD + f"NOOP-macos-v{version}.zip", DOWNLOAD + f"NOOP-android-v{version}.apk",
                 DOWNLOAD + f"NOOP-android-debug-v{version}.apk", DOWNLOAD + "lift-log-program-template.xlsx"}
        for guide in ["README.md", "docs/INSTALL.md"]:
            with self.subTest(guide=guide):
                self.assertEqual(set(re.findall(r'https://[^()\s]+/releases/download/[^()\s]+', read(guide))), files)
        for label in [f"IPA · {iphone}", f"APK · {android}", f"Universal ZIP · {mac}"]:
            self.assertIn(label, read("README.md"))
        builds = f"iPhone {iphone} · macOS {mac} · Android {android}"
        for notes in ("CHANGELOG.md", f"docs/releases/v{version}.md"):
            with self.subTest(notes=notes):
                # Check the newest entry. Earlier release numbers are part of the record.
                header = next(line for line in read(notes).splitlines() if line.startswith("**iPhone ")
                              or (line.startswith("**") and " · iPhone " in line))
                self.assertTrue(header.endswith(builds + "**"), header)
        feed = json.loads(read("altstore-source.json"))
        self.assertEqual(feed["sourceURL"], RAW + "altstore-source.json")
        self.assertEqual(feed["website"], SITE)
        app, = feed["apps"]
        self.assertEqual(app["name"], "noopU")
        self.assertEqual(app["bundleIdentifier"], "com.noopapp.noop")
        for row in (app, app["versions"][0]):
            self.assertEqual((row["version"], row["buildVersion"], row["downloadURL"]), (version, iphone, ipa))
            self.assertEqual(row["size"], app["size"])
            self.assertGreater(row["size"], 0)

    def test_gallery(self):
        self.assertEqual(png_size(GALLERY + "hero.png"), (2560, 1280))
        self.assertEqual(png_size(GALLERY + "social.png"), (1280, 640))
        self.assertLess((ROOT / GALLERY / "social.png").stat().st_size, 1_000_000)
        feed = json.loads(read("altstore-source.json"))
        app, = feed["apps"]
        self.assertTrue(app["iconURL"].startswith(RAW))
        self.assertEqual(png_size(app["iconURL"].removeprefix(RAW)), (1024, 1024))
        shots = app["screenshots"]
        urls = [item["imageURL"] for item in shots]
        self.assertEqual(urls, app["screenshotURLs"])
        self.assertEqual(len(urls), len(set(urls)))
        self.assertEqual(set(urls), {RAW + GALLERY + name + ".png" for name in
                                     ("today", "sleep", "charge", "health", "trends", "stress")})
        for item in shots:
            width, height = png_size(item["imageURL"].removeprefix(RAW))
            self.assertEqual((width, height), (item["width"], item["height"]))
            self.assertGreater(height, width)


if __name__ == "__main__":
    unittest.main()
