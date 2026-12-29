"""Check the public noopU listing and the saved NOOP addresses after the package checks.

Use from app/ on the released main revision. Pass the directory with the verified files.
Fetch public GitHub URLs only. GitHub's download redirects contain temporary parameters,
so avoid logging full download destinations.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.parse import urlsplit


HOME = "https://github.com/UtkuDenizAltiok/"
RAW = "https://raw.githubusercontent.com/UtkuDenizAltiok/"
NEW = "noopU"
OLD = "noop"
RELEASE = "/releases/tag/testing-latest"
FILES = "/releases/download/testing-latest/"


def digest(path):
    with path.open("rb") as data:
        return hashlib.file_digest(data, "sha256").hexdigest()


def fetch(url, target):
    return subprocess.check_output([
        "curl", "--disable", "--silent", "--show-error", "--fail", "--location",
        "--retry", "2", "--max-time", "180", "--proto", "=https", "--proto-redir", "=https",
        "--output", str(target), "--write-out", "%{url_effective}", url,
    ], text=True).strip()


def check(condition, description):
    if not condition:
        raise SystemExit(description)


def compare(url, local, temporary, label):
    fetch(url, temporary)
    check(digest(temporary) == digest(local), "Public content differs for " + label)
    print("Matches", label)


def run(directory):
    source = Path("altstore-source.json")
    feed = json.loads(source.read_bytes())
    app, = feed["apps"]
    base = RAW + NEW + "/main/"
    check(feed["sourceURL"] == base + source.name, "Unexpected source location")
    check(feed["iconURL"] == app["iconURL"], "Different feed and app icons")
    images = [app["iconURL"], *(s["imageURL"] for s in app["screenshots"])]
    check(images[1:] == app["screenshotURLs"], "Legacy screenshot list differs")
    version = app["version"]
    check(isinstance(version, str) and re.fullmatch(r"[0-9]+(?:\.[0-9]+){2}", version),
          "Unexpected marketing version")
    pages = ("README.md", "docs/INSTALL.md", "docs/HARDWARE.md", "docs/READINGS.md",
             "docs/PRIVACY_SECURITY.md", "SECURITY.md", "SUPPORT.md", "docs/releases/testing.md",
             f"docs/releases/v{version}.md")
    names = [f"NOOP-ios-unsigned-v{version}.ipa", f"NOOP-macos-v{version}.zip",
             f"NOOP-android-v{version}.apk", f"NOOP-android-debug-v{version}.apk",
             "lift-log-program-template.xlsx"]
    check(all((directory / name).is_file() for name in names), "Provide all five verified files")
    with tempfile.TemporaryDirectory() as work:
        temp = Path(work) / "fetch"
        for repo in (NEW, OLD):
            for page in ("", RELEASE):
                end = fetch(HOME + repo + page, temp)
                check(end == HOME + NEW + page, "Unexpected redirect from " + repo + page)
                print("Page", repo + page, "reaches noopU")
            compare(RAW + repo + "/main/" + source.name, source, temp, repo + " source")
        for page in pages:
            compare(base + page, Path(page), temp, page)
        # The README walkthrough and the install feed show different examples.
        # Verify both, including tap-through details outside the six feed images.
        attached = re.findall(r'(?:src|href)="(docs/assets/noopu/[a-z0-9-]+\.png)"'
                              r'|\]\((docs/assets/noopu/[a-z0-9-]+\.png)\)', Path("README.md").read_text())
        extras = [base + (a or b) for a, b in attached]
        extras.extend([base + "docs/assets/noopu/hero.png", base + "docs/assets/noopu/social.png"])
        for url in dict.fromkeys(images + extras):
            check(url.startswith(base) and not urlsplit(url).query, "Unexpected gallery URL")
            local = Path(url[len(base):])
            check(local.resolve().is_relative_to(Path.cwd()) and local.suffix == ".png", "Unexpected gallery path")
            compare(url, local, temp, str(local))
        for name in names:
            compare(HOME + OLD + FILES + name, directory / name, temp, "legacy " + name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    run(parser.parse_args().directory)
