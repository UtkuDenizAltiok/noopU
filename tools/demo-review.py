"""Helpers used only by demo-upgrade.sh --review. Only the newly created simulator and cache copy."""

import contextlib
import datetime as dt
import io
import runpy
import zipfile
import json
from pathlib import Path
import sqlite3
import subprocess
import sys

CACHE = (Path.home() / "Library/Caches/noop-handbook").resolve()
BUNDLE = "com.noopapp.noop"


def route(path):
    path = Path(path).resolve()
    rel = path.relative_to(CACHE).parts
    if len(rel) != 3 or not (
        rel[0].startswith("demo-upgrade.") and rel[1].startswith("temporary.") and rel[2] == "old"
    ):
        raise SystemExit("Expected the throwaway upgrade folder")
    host = path / "StrandiOS/App/StrandiOSApp.swift"
    text = host.read_text()
    anchor = '        case "today":    return AnyView(TodayView())'
    if text.count(anchor) != 1:
        raise SystemExit("Check the demo route")
    host.write_text(
        text.replace(
            anchor,
            """        case "review":
            return AnyView(ScrollView {
                DeveloperExportCard().padding()
            }.defaultScrollAnchor(args.contains("--bottom") ? .bottom : .top))
"""
            + anchor,
        )
    )

    card = path / "Strand/Screens/CheckInViews.swift"
    text = card.read_text()
    needle = "        .task(id: reviewRevision) {"
    assert text.count(needle) == 1
    card.write_text(
        text.replace(
            needle,
            """        .task {
            guard CommandLine.arguments.contains("--sample-archive") else { return }
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            let destination = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            // Check the real archive writer in this disposable simulator only.
            let fm = FileManager.default
            let probe = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            defer { try? fm.removeItem(at: probe) }
            let archive = RawHistoryArchive(directory: probe)
            var verdict = "write failed"
            let frame: [UInt8] = [0xAA, 0x01, 0, 0, 47, 25, 0x01]
            if case .written(count: 1) = archive.archive([frame], trim: 1, family: .whoop4) {
                do {
                    let attrs = try [probe, archive.fileURL].map {
                        try fm.attributesOfItem(atPath: $0.path)[.protectionKey] as? FileProtectionType
                    }
                    if attrs.allSatisfy({ $0 == nil }) {
                        verdict = "attributes unavailable"
                    } else {
                        verdict = attrs.allSatisfy({ $0 == .completeUntilFirstUserAuthentication })
                            ? "file and directory match" : "unexpected protection"
                    }
                } catch { verdict = "attribute read failed" }
            }
            try? verdict.write(to: destination.appendingPathComponent("protection.txt"), atomically: true, encoding: .utf8)
            let status = await DeveloperExport.make(model: model, live: live)
            switch status {
            case .ready(let file):
                try? FileManager.default.moveItem(at: file, to: destination.appendingPathComponent("fixture.zip"))
            case .failed(let error):
                try? error.write(to: destination.appendingPathComponent("error.txt"), atomically: true, encoding: .utf8)
            }
        }
"""
            + needle,
        )
    )


def seed(sim, version, build):
    devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "booted", "-j"]))
    matching = [d for group in devices["devices"].values() for d in group if d["udid"] == sim]
    if len(matching) != 1 or not matching[0]["name"].startswith("noopU upgrade demo-upgrade."):
        raise SystemExit("Use only a new upgrade simulator")
    root = Path(
        subprocess.check_output(
            ["xcrun", "simctl", "get_app_container", sim, BUNDLE, "data"], text=True
        ).strip()
    ).resolve()
    if f"/{sim}/data/Containers/Data/Application/" not in str(root):
        raise SystemExit("Unexpected simulator path")
    path = (root / "Library/Application Support/OpenWhoop/whoop.sqlite").resolve(strict=True)
    path.relative_to(root)
    with sqlite3.connect(path.as_uri() + "?mode=rw", uri=True) as db:
        if db.execute("SELECT COUNT(*) FROM dailyMetric").fetchone()[0] < 120:
            raise SystemExit("Seed the throwaway simulator first")
        today = dt.date.today()
        for age in [35] if version == "legacy" else range(1, 22):
            date = today - dt.timedelta(days=age)
            day = date.isoformat()
            ts = int(dt.datetime.combine(date, dt.time(hour=8, tzinfo=dt.timezone.utc)).timestamp())
            rating = 1 + age % 5
            note = dict(
                capturedAt=ts,
                manual=age == 2,
                updating=age == 3,
                charge=rating * 20,
                rest=100 - rating * 10,
                stress=(5 - rating) * 0.6,
                shownStart=ts - 29000,
                shownEnd=ts - 600,
                timing="right",
            )
            if version == "current":
                note.update(build=build, utcOffsetMinutes=0)
                if age == 3:
                    note.update(captureIssues=["syncPending", "computing"])
                    for key in ("charge", "rest", "stress"):
                        del note[key]
            else:
                note.update(build=build)
            for i, question in enumerate(["rested", "slept well", "relaxed"]):
                context = None if i else "NOOP check-in v1 " + json.dumps(note)
                db.execute(
                    "INSERT INTO journal (deviceId,day,question,answeredYes,notes,numericValue)"
                    " VALUES ('noop-journal',?,?,1,?,?)",
                    (day, f"Check-in: {question} (1-5)", context, rating),
                )
        print("Inserted demo check-ins", version)
    db.close()


def verify(folder, expected_build):
    """Compare the actual simulator export with both the app and the generated store."""
    root = Path(folder).resolve(strict=True)
    if root.parent != CACHE or not root.name.startswith("demo-upgrade."):
        raise SystemExit("Expected the disposable upgrade output")
    archive = root / "fixture.zip"
    with zipfile.ZipFile(archive) as z:
        snapshot = json.loads(z.read("lab.json"))
        device = json.loads(z.read("device.json"))
        meta = json.loads(z.read("meta.json"))
        guide = json.loads(z.read("review-map.json"))
        assert meta["build"]["channel"] == "Simulator" and meta["source"] == ["Demo session"]
        assert guide["schema"] == snapshot["reviewMapVersion"] == 1
        assert guide["appBuild"] == device["build"] and guide["simulator"] and guide["demoSeedRequested"]
        assert guide["tables"]["journal"]["rows"] == 186
        with zipfile.ZipFile(io.BytesIO(z.read("noop-backup.noopbak"))) as backup:
            assert guide["settingsIncluded"] == ("settings.json" in backup.namelist())
        assert device["schema"] == snapshot["deviceEvidenceVersion"] == 1
        assert device["platform"] == "iOS" and device["simulator"] and device["build"] == str(expected_build)
        assert "Private AI review" in z.read("README.md").decode()
        assert device["nonFiniteValuesOmitted"] == 0
        assert "identifierForVendor" not in device and "deviceName" not in device
        assert {"diagnostics", "windows"} == set(device["metricKit"])
        for point in ("start", "end"):
            state = device[point]
            assert "thermal" in state and "processCpuSeconds" in state and "footprintMiB" in state
            assert "batteryPercent" not in state or 0 <= state["batteryPercent"] <= 100
        stages = device["preparation"]
        assert all(stages[k] >= 0 for k in ("backupMs", "diagnosticsMs", "readingsMs"))
        assert abs(sum(stages[k] for k in ("backupMs", "diagnosticsMs", "readingsMs")) - stages["totalMs"]) < 0.01
        if (
            snapshot["app"]["build"] != str(expected_build)
            or snapshot["detailVersion"] != 2
            or snapshot["checkInReadFailed"]
            or snapshot["nonFiniteValuesOmitted"] != 0
            or len(snapshot["dailyReview"]) < 119
        ):
            raise SystemExit("Review the simulated report contents")
    cold = runpy.run_path(str(Path(__file__).with_name("test_zip_handoff.py")))["receive_simulation"](archive)
    lab = runpy.run_path(str(Path(__file__).with_name("lab.py")))
    lab["review"].__globals__["PRIVATE"] = root / "generated"
    with contextlib.redirect_stdout(io.StringIO()):
        page = lab["review"](archive, 90, True, demonstration=True)
    report = json.loads(page.with_suffix(".json").read_bytes())
    summary = report["diary"]["summary"]
    if not (
        report["checks"]["indexVerified"]
        and report["checks"]["mapVerified"]
        and cold["simulator"] and cold["demo"]
        and cold["tables"] == len(guide["tables"])
        and cold["days"] == len(report["daily"])
        and cold["workouts"] == len(report["workouts"])
        and cold["nights"] == report["origin"]["nightsExamined"]
        and cold["snapshots"] == summary["answered"]
        and cold["pending"] == report["diary"]["flags"].get("syncPending")
        and cold["sensorRows"] == {"hrSample": 0, "rrInterval": 0}
        and report["origin"]["nightsWithUsablePairs"] == report["origin"]["nightsWithHeart"] == 0
        and report["checks"]["comparison"] == "matches"
        and report["checks"]["database"] == "quick_check passed"
        and report["diary"]["flags"].get("syncPending") == 1
        and report["tables"]["journal"] == 186
        and summary["answered"] == 22
        and summary["otherBuild"] == 1
        and summary["pairedMornings"] == 19
        and summary["comparedMornings"] == 12
        and page.is_file()
    ):
        raise SystemExit("Simulator export and private reader disagree")
    print("Simulator report, file hashes, journal and independent comparison passed")
    print("ZIP-only simulation agreed on", cold["tables"], "tables,", cold["days"], "days and",
          cold["snapshots"], "check-ins including", cold["pending"], "pending")


if __name__ == "__main__":
    if sys.argv[1] == "verify":
        verify(sys.argv[2], int(sys.argv[3]))
    elif sys.argv[1] == "route":
        route(sys.argv[2])
    elif sys.argv[1] == "seed" and sys.argv[3] in ("legacy", "current"):
        seed(sys.argv[2], sys.argv[3], int(sys.argv[4]))
    else:
        raise SystemExit("Only run this from demo-upgrade.sh --review")
