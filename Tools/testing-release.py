#!/usr/bin/env python3
"""Check the staged packages and generate the rolling release header consumed by each app."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import re
import zipfile


def required(pattern, source):
    match = re.search(pattern, source, flags=re.MULTILINE)
    if not match:
        raise ValueError(f"Missing release setting {pattern}")
    return match.group(1)


def release_notes(folder, repository, commit, *, guide_revision=None):
    # Updated guides can postdate the compiled code. Pin the guides and build separately.
    if guide_revision is not None and not re.fullmatch(r"[0-9a-f]{40}", guide_revision):
        raise ValueError("The guide revision must be a full commit ID")
    guide_revision = guide_revision or commit
    project = Path("project.yml").read_text()
    version = required(r'^\s*MARKETING_VERSION: "(\d+\.\d+\.\d+)"', project)
    phone = required(r'^\s*CURRENT_PROJECT_VERSION: "(\d+)"', project)
    mac = plistlib.loads(Path("Strand/Resources/Info.plist").read_bytes())["CFBundleVersion"]
    android = required(r'^\s*versionCode = (\d+)$', Path("android/app/build.gradle.kts").read_text())
    ipa = f"NOOP-ios-unsigned-v{version}.ipa"
    desktop = f"NOOP-macos-v{version}.zip"
    release = f"NOOP-android-v{version}.apk"
    debug = f"NOOP-android-debug-v{version}.apk"
    sheet = "lift-log-program-template.xlsx"
    names = {ipa, desktop, release, debug, sheet}
    if {p.name for p in folder.iterdir()} != names:
        raise ValueError("Expected both APKs, the Mac ZIP, the iPhone IPA and the Lift Log template")
    if (folder / sheet).read_bytes() != Path("docs", sheet).read_bytes():
        raise ValueError("Unexpected Lift Log file")
    for name in sorted(names):
        with zipfile.ZipFile(folder / name) as package:
            if package.testzip() is not None:
                raise ValueError(f"Damaged archive {name}")
            if name in (release, debug):
                flavor = "staging" if name == release else "debug"
                manifest = package.read("AndroidManifest.xml")
                for field in [f"com.noop.whoop.{flavor}", f"{version}-{flavor}"]:
                    if all(field.encode(enc) not in manifest for enc in ("utf-16le", "utf-8")):
                        raise ValueError(f"{name} missing {field}")
            elif name == ipa:
                root = "Payload/noopU.app/"
                if any(p.startswith(root + "Watch/") for p in package.namelist()):
                    raise ValueError("Unexpected Watch bundle")
                for path, bundle in [(root + "Info.plist", "com.noopapp.noop"),
                                     (root + "PlugIns/NOOPWidgets.appex/Info.plist", "com.noopapp.noop.widgets")]:
                    info = plistlib.loads(package.read(path))
                    if info.get("CFBundleDisplayName") != "noopU":
                        raise ValueError("Wrong iPhone or widget display name")
                    if info["CFBundleIdentifier"] != bundle or info["AppGroupIdentifier"] != "group.com.noopapp.noop.staging":
                        raise ValueError("iPhone identifier or group mismatch")
                    if (info["CFBundleShortVersionString"], info["CFBundleVersion"]) != (version, phone):
                        raise ValueError("iPhone build mismatch")
            elif name == desktop:
                paths = [p for p in package.namelist() if re.fullmatch(r"[^/]+\.app/Contents/Info.plist", p)]
                if paths != ["noopU.app/Contents/Info.plist"]:
                    raise ValueError("Missing Mac application")
                info = plistlib.loads(package.read(paths[0]))
                if info.get("CFBundleDisplayName") != "noopU":
                    raise ValueError("Wrong Mac display name")
                if info["CFBundleIdentifier"] != "com.noopapp.noop.staging":
                    raise ValueError("Mac identifier mismatch")
                if (info["CFBundleShortVersionString"], info["CFBundleVersion"]) != (version, mac):
                    raise ValueError("Mac build mismatch")
    # The NOOP-* asset paths remain stable for saved direct links and AltStore.
    site = f"https://github.com/{repository}"
    files = f"{site}/releases/download/testing-latest"
    # Both apps strip bold and stop at "Downloads". Keep Markdown links, images and
    # checksums out of the text preview. Android counts UTF-16 units for its limit.
    text = Path("docs/releases/testing.md").read_text(encoding="utf-8").strip()
    intro, _, details = text.partition("\n\n")
    plain = intro.replace("**", "").strip()
    if (not plain or "Downloads" in intro or len(plain.encode("utf-16-le")) // 2 > 700
            or re.search(r"(?i)https?://|\[|<|^#", intro)):
        raise ValueError("Use a short first paragraph without links for the in-app preview")
    # Keep the first line stable. Settings and the optional update notice read platform builds here.
    notes = [
        f"noopU {version} · iPhone {phone} · macOS {mac} · Android {android}",
        "",
        intro,
        "",
        "## Downloads",
        "",
        f"- [**iPhone · IPA**]({files}/{ipa}) — Use AltStore or SideStore with the same Apple ID. Keep the widget.",
        f"- [**Android · APK**]({files}/{release}) or [**Debug APK**]({files}/{debug}) — Keep the variant you already use.",
        f"- [**Mac · universal ZIP**]({files}/{desktop}) — Unzip and move noopU to Applications. Ad hoc signed and unnotarized.",
        f"- [**Lift Log · Excel template**]({files}/{sheet}) — Fill in a copy to import a program.",
        "",
        "Open noopU once after updating. The original NOOP filenames preserve saved links. Only install packages from this repository.",
        "",
        f"[Installation]({site}/blob/{guide_revision}/docs/INSTALL.md) · [Hardware]({site}/blob/{guide_revision}/docs/HARDWARE.md) · "
        f"[Reading guide]({site}/blob/{guide_revision}/docs/READINGS.md) · [Build source]({site}/commit/{commit})",
        "",
        f"![noopU Today and Sleep with synthetic data](https://raw.githubusercontent.com/{repository}/{commit}/docs/assets/noopu/social.png)",
        "",
    ]
    if details.strip():
        notes.extend(["## What changed", "", details.strip(), ""])
    notes.extend(["## SHA-256", ""])
    for name in sorted(names):
        with (folder / name).open("rb") as f:
            digest = hashlib.file_digest(f, "sha256").hexdigest()
        notes.append(f"- `{digest}`  `{name}`")
    return "\n".join(notes)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("repository")
    parser.add_argument("commit")
    parser.add_argument("--guide-revision", help="Pin updated reader guides without changing the build source")
    args = parser.parse_args()
    print(release_notes(args.folder, args.repository, args.commit, guide_revision=args.guide_revision))
