#!/usr/bin/env python3
# /// script
# requires-python = ">=3.12"
# dependencies = ["markdown-it-py==4.0.0"]
# ///
"""Generate the GitHub Pages branch in a NEW folder from app/ with uv run --script.
No upload, owner file, capture ZIP or external data input is accepted.
"""

import json
from pathlib import Path
import re
import runpy
import shutil
import sys
import tempfile
from urllib.parse import urljoin
from markdown_it import MarkdownIt

HERE = Path(__file__).resolve().parent
TOOLS = HERE.parent
REPO = "https://github.com/UtkuDenizAltiok/noopU"
BOOK = REPO + "/blob/handbook/"
RELEASE = REPO + "/releases/download/testing-latest/"
EXPECTED = {
    "index.html",
    "site.css",
    "icon.png",
    "today.png",
    "sleep.png",
    "social.png",
    "report/index.html",
    "report/example.json",
    "audit/index.html",
    ".nojekyll",
}


def audit():
    text = (TOOLS.parent / "audits/full-review-2026-12-29.md").read_text()

    def link(m):
        return "](" + urljoin(BOOK + "audits/", m[1]) + ")"

    text = re.sub(r"\]\(((?!https://)[^()]+)\)", link, text)
    content = MarkdownIt("commonmark", {"html": False}).enable("table").render(text)
    content = content.replace("<table>", '<div class="wide" tabindex="0"><table>').replace(
        "</table>", "</table></div>"
    )
    return f"""<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none';style-src 'self';img-src 'self';base-uri 'none';form-action 'none'">
<title>noopU · Release and data review</title>
<link rel="stylesheet" href="../site.css"><link rel="icon" href="../icon.png"></head>
<body><header><nav class="wrap" aria-label="Main">
<a href="../" class="brand"><img src="../icon.png" alt="" width="38" height="38">noop<span>U</span></a>
<div><a href="../report/">Sample report</a><a href="{REPO}/actions">Build checks ↗</a></div>
</nav></header><main class="audit">{content}</main>
<footer><div class="wrap"><a href="../">Project home</a> · <a href="{REPO}">Source on GitHub</a> · <a href="{REPO}/releases/tag/testing-latest">Public downloads</a></div></footer></body></html>"""


def sample(out):
    test = runpy.run_path(str(TOOLS / "test_full_review.py"))
    with tempfile.TemporaryDirectory(prefix="noopu-generated-") as tmp:
        folder = Path(tmp).resolve()
        page = test["paired_demo"](folder)
        if not page.resolve().is_relative_to(folder):
            raise ValueError("Example must originate in the generated fixture directory")
        data = json.loads(page.with_suffix(".json").read_bytes())
        html = page.read_text()
    if not (
        data["demonstration"] is True
        and data["through"] == "2026-01-31"
        and len(data["daily"]) == 32
        and data["checks"]["comparison"] == "matches"
        and data["followUp"]["freshMornings"] == 7
        and "Generated records only" in html
    ):
        raise ValueError("Expected the labelled synthetic January fixture")
    (out / "example.json").write_text(json.dumps(data, indent=2, ensure_ascii=False, allow_nan=False) + "\n")
    html = html.replace(
        "<header>",
        '<nav aria-label="Project"><a href="../">← noopU</a><a href="../audit/">Engineering audit</a><a href="example.json">Sample JSON</a></nav><header>',
        1,
    )
    html = html.replace("Offline report · Store both files privately", "Public sample · Generated data only")
    html = html.replace("Your private review", "Sample review")
    (out / "index.html").write_text(html)


def validate(folder):
    files = {p.relative_to(folder).as_posix() for p in folder.rglob("*") if p.is_file()}
    if files != EXPECTED or any(p.is_symlink() for p in folder.rglob("*")):
        raise ValueError("Unexpected site inventory")
    for f in files:
        raw = (folder / f).read_bytes()
        if any(
            marker in raw
            for marker in (
                b"/Users/",
                b"/private/tmp/",
                b"noop-private-",
                b"NOT_FOR_EXPORT",
                b"file://",
                b"<script",
                b"<form",
                b"@REPO@",
                b"@FILE@",
                b"@VERSION@",
                b"@BOOK@",
                b"@DOC@",
            )
        ):
            raise ValueError("Unexpected content in " + f)
        if f.endswith(".html"):
            for ref in re.findall(r'(?:href|src)="([^"]+)"', raw.decode()):
                if ref.startswith(("https://", "#")):
                    continue
                path = (folder / f).parent / ref.split("#")[0]
                path = path / "index.html" if path.is_dir() else path
                if not path.resolve().is_relative_to(folder.resolve()) or not path.is_file():
                    raise ValueError("Invalid internal link " + ref)


def build(folder):
    version = re.search(r'MARKETING_VERSION: "([0-9.]+)"', Path("project.yml").read_text())[1]
    html = (HERE / "index.html").read_text()
    for token, val in {
        "@REPO@": REPO,
        "@BOOK@": BOOK,
        "@DOC@": REPO + "/blob/main/docs/",
        "@FILE@": RELEASE,
        "@VERSION@": version,
    }.items():
        html = html.replace(token, val)
    folder.mkdir()
    (folder / "index.html").write_text(html)
    (folder / ".nojekyll").touch()
    (folder / "audit").mkdir()
    (folder / "audit/index.html").write_text(audit())
    (folder / "report").mkdir()
    sample(folder / "report")
    shutil.copyfile(HERE / "site.css", folder / "site.css")
    shutil.copyfile("Strand/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128.png", folder / "icon.png")
    for name in ("today", "sleep", "social"):
        shutil.copyfile(f"docs/assets/noopu/{name}.png", folder / (name + ".png"))
    validate(folder)
    print("Public examples and links checked.", len(EXPECTED), "files.")


if __name__ == "__main__":
    build(Path(sys.argv[1]))
