"""Recreate the two GitHub examples. No external inputs are accepted."""
import argparse
import json
from pathlib import Path
import re
import runpy
import tempfile

TOOLS = Path(__file__).resolve().parent
EXAMPLE = TOOLS.parent / "examples"


def generate():
    fixture = runpy.run_path(str(TOOLS / "test_full_review.py"))
    with tempfile.TemporaryDirectory() as tmp:
        page = fixture["paired_demo"](Path(tmp))
        html = page.read_text()
        report = json.loads(page.with_suffix(".json").read_bytes())
    machine = json.dumps(report, ensure_ascii=False, allow_nan=False, sort_keys=True, indent=2) + "\n"
    if not (report.get("demonstration") is True and report["followUp"]["verifiedTotals"]
            and report["checks"]["indexVerified"] and "Generated records only" in html
            and "default-src 'none'" in html):
        raise ValueError("Expected a verified generated example")
    if re.search(r'<(?:script|form|iframe)\b|(?:href|src)="(?!#)', html, re.I):
        raise ValueError("Unexpected external content")
    if any(s in html + machine for s in (fixture["TOKEN"], "/Users/", str(Path.home()), "file://")):
        raise ValueError("Check anonymisation")
    print("Example build", report["build"], "mornings", report["diary"]["summary"]["answered"],
          "new", report["followUp"]["newByStatus"])
    return {"review.html": html.encode(), "review.json": machine.encode()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write", action="store_true")
    mode.add_argument("--check", action="store_true")
    args = parser.parse_args()
    outputs = generate()
    if EXAMPLE.is_symlink() or any((EXAMPLE / name).is_symlink() for name in outputs):
        raise ValueError("Expected ordinary example files")
    for name, content in outputs.items():
        path = EXAMPLE / name
        if args.write:
            EXAMPLE.mkdir(exist_ok=True)
            path.write_bytes(content)
        elif path.read_bytes() != content:
            raise SystemExit(f"Outdated generated example {name}")
    print("Both example files verified")


if __name__ == "__main__":
    main()
