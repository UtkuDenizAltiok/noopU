"""Generate noopU's rolling AltStore entry from the verified testing IPA in the app checkout."""
import argparse
from datetime import date
import json
from pathlib import Path
import plistlib
import struct
import zipfile


REPO = "UtkuDenizAltiok/noopU"
SITE = "https://github.com/" + REPO
RAW = "https://raw.githubusercontent.com/" + REPO + "/main/"
ICON = RAW + "StrandiOS/Resources/Assets.xcassets/AppIcon.appiconset/icon_1024.png"


def gallery():
    shots = []
    for name in ("today", "sleep", "charge", "health", "trends", "stress"):
        path = Path(f"docs/assets/noopu/{name}.png")
        with path.open("rb") as image:
            header = image.read(24)
        if header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
            raise ValueError(f"Invalid screenshot {path}")
        width, height = struct.unpack(">II", header[-8:])
        if width < 700 or height <= width:
            raise ValueError(f"Use full portrait captures for {path}")
        shots.append(dict(imageURL=RAW + path.as_posix(), width=width, height=height))
    return shots


def generate(ipa, published):
    with zipfile.ZipFile(ipa) as z:
        info = plistlib.loads(z.read("Payload/noopU.app/Info.plist"))
        widget = plistlib.loads(z.read("Payload/noopU.app/PlugIns/NOOPWidgets.appex/Info.plist"))
    if any(item.get("CFBundleDisplayName") != "noopU" for item in (info, widget)):
        raise ValueError("Wrong app or widget display name")
    bundle, build = info["CFBundleIdentifier"], info["CFBundleVersion"]
    if bundle != "com.noopapp.noop" or widget["CFBundleIdentifier"] != bundle + ".widgets":
        raise ValueError("Check app and widget identity before publishing")
    if widget["CFBundleVersion"] != build:
        raise ValueError("Mismatched widget and app builds")
    version = info["CFBundleShortVersionString"]
    url = f"{SITE}/releases/download/testing-latest/NOOP-ios-unsigned-v{version}.ipa"
    description = f"noopU {version} ({build}). Clearer VoiceOver labels, updated backup and storage libraries, and better error reporting for workout imports. Open the app once after updating."
    if int(build) >= 453:
        description = (f"noopU {version} ({build}). The full private report includes available app performance "
                       "history, phone conditions and instructions for your AI reviewer. Open the app once after updating.")
    if int(build) >= 454:
        description = (f"noopU {version} ({build}). The full private report lists the data in the backup, explains "
                       "timestamps and links to its source code. Open the app once after updating.")
    if int(build) >= 455:
        description = (f"noopU {version} ({build}). The WHOOP history reader and Oura clock checks now follow "
                       "the calendar. Open the app once after updating.")
    entry = dict(version=version, buildVersion=build, date=published.isoformat(),
                 localizedDescription=description, downloadURL=url, size=ipa.stat().st_size,
                 minOSVersion=info["MinimumOSVersion"])
    privacy = {k: v for source in (info, widget) for k, v in source.items() if k.endswith("UsageDescription")}
    permissions = dict(entitlements=["com.apple.developer.healthkit", "com.apple.developer.healthkit.access",
                                     "com.apple.security.application-groups"], privacy=privacy)
    screenshots = gallery()
    app = dict(name="noopU", bundleIdentifier=bundle, developerName="Utku Deniz Altiok",
               subtitle="An independent WHOOP companion",
               localizedDescription="noopU reads your strap over Bluetooth and computes Charge, Effort and Rest on your phone. "
               "Check each night’s inputs, compare weeks, and keep a Lift Log. Screens use synthetic data. "
               "Independent continuation of NOOP by NoopApp. Unaffiliated with WHOOP. " + SITE,
               iconURL=ICON, tintColor="44E2B0", category="healthcare-fitness", screenshots=screenshots,
               screenshotURLs=[item["imageURL"] for item in screenshots],
               versions=[entry], appPermissions=permissions, version=version, buildVersion=build,
               versionDate=entry["date"], versionDescription=description, downloadURL=url,
               size=entry["size"], minOSVersion=entry["minOSVersion"])
    return dict(name="noopU", identifier="com.noopapp.noop.utkudenizaltiok.testing",
                sourceURL=RAW + "altstore-source.json", subtitle="Your strap. Your history. On your iPhone.",
                description="noopU for iPhone, developed independently from NOOP 12.0.0. "
                "Visit the project for Android and Mac downloads.",
                iconURL=ICON, website=SITE, tintColor="44E2B0", apps=[app], news=[])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("published", type=date.fromisoformat)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    path = Path("altstore-source.json")
    source = generate(args.ipa, args.published)
    if args.check:
        if json.loads(path.read_text()) != source:
            raise SystemExit("AltStore source differs from the package or release date")
    else:
        path.write_text(json.dumps(source, indent=2, ensure_ascii=False) + "\n")
