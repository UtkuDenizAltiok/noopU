"""Build a local release IPA from committed app source, without paths to a personal checkout.

Run from app/. Requires Xcode, XcodeGen and the handbook. Does not install or upload anything.
The live checkout, generated Xcode project, simulator and AltStore source are left as they are.
"""
import os
from pathlib import Path
import plistlib
import runpy
import shutil
import subprocess
import tempfile
import zipfile


def run(*args, cwd):
    subprocess.run(args, cwd=cwd, check=True)


def main():
    os.umask(0o077)
    project = Path.cwd()
    check = runpy.run_path(str(Path(__file__).with_name("public-release.py")))["check_builder_paths"]
    revision = subprocess.check_output(["git", "rev-parse", "--verify", "HEAD^{commit}"], text=True).strip()
    tracked = subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip()
    if Path(tracked).resolve() != project or not (project / "project.yml").is_file():
        raise SystemExit("Run from the app checkout")
    print("Building committed source", revision, flush=True)
    with tempfile.TemporaryDirectory(prefix="noopu-iphone-", dir="/private/tmp") as work:
        base = Path(work)
        exported = base / "source"
        exported.mkdir()
        with subprocess.Popen(["git", "archive", revision], stdout=subprocess.PIPE) as archive:
            subprocess.run(["tar", "-xf", "-", "-C", exported], stdin=archive.stdout, check=True)
            if archive.wait() != 0:
                raise SystemExit("Could not export the chosen commit")
        run("xcodegen", "generate", cwd=exported)
        dd = base / "dd"
        run("xcodebuild", "-project", "Strand.xcodeproj", "-scheme", "NOOPiOS", "-configuration", "Release",
            "-destination", "generic/platform=iOS", "-derivedDataPath", dd, "-jobs", "4",
            f"NOOP_SOURCE_REVISION={revision}", "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "CODE_SIGN_IDENTITY=", "build", cwd=exported)
        app = base / "Payload/noopU.app"
        app.parent.mkdir()
        run("ditto", dd / "Build/Products/Release-iphoneos/noopU.app", app, cwd=exported)
        if (app / "Watch").exists():
            (app / "Watch").rename(base / "omitted-watch")
        run("Tools/prepare-ios-sideload-app.sh", app, cwd=exported)
        info = plistlib.loads((app / "Info.plist").read_bytes())
        if "NoopSourceRevision" in info and info["NoopSourceRevision"] != revision:
            raise SystemExit("The package reports a different source revision")
        version = info["CFBundleShortVersionString"]
        if info["CFBundleIdentifier"] != "com.noopapp.noop" or not all(
                field.isascii() and field.isdigit() for field in version.split(".")):
            raise SystemExit("Review app identity and version")
        package = base / f"NOOP-ios-unsigned-v{version}.ipa"
        run("zip", "-qry", package, "Payload", cwd=base)
        with zipfile.ZipFile(package) as ipa:
            if ipa.testzip() is not None:
                raise SystemExit("Corrupt archive")
            check(ipa)
        parent = Path.home() / "Library/Caches/noop-handbook/builds"
        parent.mkdir(parents=True, exist_ok=True)
        out = Path(tempfile.mkdtemp(prefix="phone-", dir=parent))
        (out / "revision").write_text(revision + "\n")
        shutil.copyfile(package, out / package.name)
        print("Checked builder paths for iPhone", info["CFBundleVersion"])
        print(out / package.name)


if __name__ == "__main__":
    main()
