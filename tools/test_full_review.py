"""Generated-only tests. Run with python3.12 -I. --preview NEW_DIRECTORY writes a labelled example."""

import contextlib
from datetime import datetime, timedelta, timezone
import hashlib
import io
import json
from pathlib import Path
import runpy
import shutil
import sqlite3
import sys
import tempfile
import unittest
import zipfile

HERE = Path(__file__).resolve().parent
lab = runpy.run_path(str(HERE / "lab.py"))
full = runpy.run_path(str(HERE / "full-review.py"))
reference = runpy.run_path(str(HERE / "measurement-review/feedback.py"))
QUESTIONS = tuple(lab["CHECKIN"])
BUILD = 453
# The independent calendar check intentionally uses a fixed historical version.
REFERENCE_BUILD = 450
BASE = datetime(2026, 1, 31, 8, tzinfo=timezone.utc)
TOKEN = "NOT_FOR_EXPORT"


def raw(x):
    return json.dumps(x, allow_nan=False).encode()


def zip_bytes(parts):
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w", compression=zipfile.ZIP_DEFLATED) as z:
        for k, v in parts.items():
            z.writestr(k, v)
    return data.getvalue()


def fixture(root, change=None, *, interrupted=False, days_ago=0):
    sql = root / "fixture.sqlite"
    db = sqlite3.connect(sql)
    db.executescript("""
    CREATE TABLE journal(day,question,numericValue,notes,deviceId,answeredYes);
    CREATE TABLE dailyMetric(day,recovery,strain,deviceId);
    CREATE TABLE metricSeries(key,day,value);
    CREATE TABLE pairedDevice(id,brand,model,nickname);
    CREATE TABLE sleepSession(startTs,endTs,startTsAdjusted,avgHrv,restingHr,deviceId,userEdited);
    CREATE TABLE hrSample(ts,deviceId,bpm);
    CREATE TABLE rrInterval(ts,deviceId,rrMs,srcChannel,ord,tsSuspect,seq);
    CREATE TABLE workout(startTs,endTs,deviceId,durationS,avgHr,maxHr,strain,energyKcal,notes);
    CREATE TABLE scoreInputProvenance(sourceId,day,key);
    """)
    db.execute("INSERT INTO pairedDevice VALUES (?, 'WHOOP', '5.0', ?)", (TOKEN, TOKEN))
    at = BASE - timedelta(days=days_ago)
    today = at.date().isoformat()
    state = dict(
        logicalDay=today,
        readingDay=today,
        connected=True,
        historyReady=True,
        historyPendingSync=False,
        syncChunks=36,
        strapBatteryPercent=68,
        strictWhoop5=True,
        decodedChunks=36,
        rejectedFrames=0,
        unarchivedRejections=0,
        unix=int(at.timestamp()),
    )
    data = dict(
        app=dict(build=str(BUILD)),
        schema=1,
        detailVersion=2,
        asOfDay=today,
        dailyReview=[],
        stressDaily=[],
        week=dict(daysWithData=5, engineBalance="balanced", adherence="allInside(days: 3)"),
        trends=[
            dict(
                chart="hrv", range=90, shownRange=30, n=29, mean=41, min=36, max=46, verdict="up(amount: 3.2)"
            ),
            dict(chart="rest", verdict=TOKEN),
        ],
        profile=dict(heightCm=170, privateNotes=TOKEN),
        napFeedback=[dict(answer="yes"), dict(answer="unsure")],
        transfer=dict(
            start=state,
            end=dict(state, unix=state["unix"] + 3),
            sourceChanged=interrupted,
            dayChanged=False,
            revisionChanged=False,
        ),
        stepCalibration=dict(
            windows=[[state["unix"] - i * 86400, 600, 610 + i] for i in range(9)],
            enabled=True,
            phoneStepsAllowed=True,
            ticksPerStepInUse=1.02,
        ),
        batterySamples=[dict(unix=state["unix"] - i * 3600, percent=68 + i) for i in range(15)],
        workouts=dict(last7Count=2, last7Minutes=60, previous7Count=2, strengthDays=1),
    )
    truth = {}
    for i in range(days_ago, 32):
        dt = BASE - timedelta(days=i)
        t, d = int(dt.timestamp()), dt.date().isoformat()
        rating = [4, 3, 4, 2, 4, 3, 5, 3, 4, 2, 3][i % 11]
        charge, rest, stress = 20 + rating * 13 + i % 6, 50 + rating * 8, 2.7 - rating * 0.44
        row = dict(
            day=d,
            charge=charge + (3 if i % 4 == 0 else 0),
            rest=rest,
            hrvMs=32 + 2 * rating + i % 6,
            sdnnIndexMs=43 + rating,
            restingBpm=62 - rating,
            steps=0 if i == 0 else 3500 + i * 431,
            sleepMinutes=360 + 20 * rating,
            lightMinutes=220 + 5 * rating,
            remMinutes=80 + 10 * rating,
            deepMinutes=60 + 5 * rating,
            exerciseCount=int(i % 4 == 0),
            effort=5 + i % 9,
            disturbances=2 + i % 2,
            respirationBpm=15 + i % 4 / 10,
            skinTemperatureC=33.8 + i % 5 / 10,
            temperatureChangeC=(i % 4 - 1) / 10,
            activeKcalEstimate=100 + i * 10,
            heartOnlySleep=False,
        )
        if i == 6:
            del row["hrvMs"]
        data["dailyReview"].append(row)
        data["stressDaily"].append(dict(day=d, value=stress))
        db.execute("INSERT INTO dailyMetric VALUES (?,?,?,?)", (d, charge + 3, 9, TOKEN))
        db.execute("INSERT INTO scoreInputProvenance VALUES (?,?,'recovery')", (TOKEN, d))
        if i == 1:
            db.execute("INSERT INTO dailyMetric VALUES (?,?,?,?)", (d, 20, 9, TOKEN + "2"))
        if i % 4 == 0:
            db.execute(
                "INSERT INTO workout VALUES (?,?,?,?,?,?,?,?,?)",
                (t - 45000, t - 43200, TOKEN, 1800, 138, 162, 11, 170, TOKEN),
            )
        if i < 5:
            a, b = t - 26400, t - 1200
            db.execute(
                "INSERT INTO sleepSession VALUES (?,?,NULL,?,?,?,0)",
                (a, b, row.get("hrvMs"), 55, TOKEN + "-noop"),
            )
            db.executemany(
                "INSERT INTO hrSample VALUES (?,?,?)",
                ((a + s, TOKEN, 55 + s % 5) for s in range(0, b - a, 60) if i != 2 or not 5400 < s < 6900),
            )
            db.executemany(
                "INSERT INTO rrInterval VALUES (?,?,?,?,0,0,0)",
                ((a + s, TOKEN, 810 + (s * 13) % 71, 5) for s in range(0, 600)),
            )
            for chan, suspect, beat in [(7, 0, 800), (6, 0, 800), (5, 1, 700), (5, 0, 2400)]:
                db.execute("INSERT INTO rrInterval VALUES (?,?,?,?,0,?,0)", (a + 1, TOKEN, beat, chan, suspect))
        manual, busy, build = i == 1, i == 3, BUILD - 1 if i == 31 else BUILD
        timing = "wrong" if i == 7 else "unsure" if i == 6 else "right"
        note = dict(
            capturedAt=t,
            manual=manual,
            updating=busy,
            build=build,
            shownStart=t - 26400,
            shownEnd=t - 1200,
            timing=timing,
            utcOffsetMinutes=0,
            other=TOKEN,
        )
        if i == 7:
            note.update(bedEstimate=0, upEstimate=450)
        if busy:
            note["captureIssues"] = ["computing", "syncPending"]
        else:
            note.update(charge=charge, rest=rest, stress=stress)
        ratings = [rating, None if i == 5 else rating, rating if i % 5 else 3]
        truth[i - days_ago] = dict(
            busy=busy,
            manual=manual,
            build=REFERENCE_BUILD if build == BUILD else REFERENCE_BUILD - 1,
            timing=timing,
            ratings=ratings,
            scores=[charge, rest, stress],
        )
        for n, key in enumerate(QUESTIONS):
            answer = ratings[n]
            snap = "NOOP check-in v1 " + json.dumps(note) if n == 0 else None
            db.execute("INSERT INTO journal VALUES (?,?,?,?, 'noop-journal',1)", (d, key, answer, snap))
            db.execute("INSERT INTO journal VALUES (?,?,?,?,?,1)", (d, key, 5, TOKEN, TOKEN))
    data["checkInReview"] = dict(reference["reference"](truth), build=BUILD)
    if change:
        change(db, data)
    db.commit()
    db.close()
    database = zip_bytes(
        {"noop-backup.sqlite": sql.read_bytes(), "settings.json": raw({"profile.heightCm": 170})}
    )
    sql.unlink()
    return {
        "lab.json": raw(data),
        "noop-backup.noopbak": database,
        "meta.json": raw(dict(schema=1, truncated=False)),
        "report.txt": (TOKEN + "\nsession ended — reason=HISTORY_COMPLETE\n").encode(),
        "README.md": b"generated",
    }


def pack(root, files, after=None, indexed=True):
    files = dict(files)
    if indexed:
        index = {k: dict(bytes=len(v), sha256=hashlib.sha256(v).hexdigest()) for k, v in files.items()}
        files["export-index.json"] = raw(dict(schema=1, format="noopU.developer-export", files=index))
    if after:
        after(files)
    path = root / "noop-lab-260131-0800.zip"
    path.write_bytes(zip_bytes(files))
    return path


def demo(root, previous=None, **options):
    lab["review"].__globals__["PRIVATE"] = root / "private"
    with contextlib.redirect_stdout(io.StringIO()):
        return lab["review"](
            pack(root, fixture(root, **options)), 32, True, demonstration=True, previous=previous
        )


def paired_demo(root):
    earlier = demo(root, days_ago=7)
    return demo(root, previous=earlier.with_suffix(".json"))


class FullReport(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        lab["review"].__globals__["PRIVATE"] = self.root / "private"

    def test_whole_file_and_storage(self):
        page = demo(self.root)
        machine = page.with_suffix(".json")
        self.assertEqual(page.stat().st_mode & 0o777, 0o600)
        self.assertEqual(page.parent.stat().st_mode & 0o777, 0o700)
        for f in (machine, page):
            self.assertNotIn(TOKEN, f.read_text())
        self.assertIn("default-src 'none'", page.read_text())
        self.assertNotIn("<script", page.read_text())
        self.assertIn("Generated records only", page.read_text())
        data = json.loads(machine.read_text())
        self.assertEqual(data["checks"]["comparison"], "matches")
        self.assertEqual(data["week"]["total"], 3)
        self.assertEqual(data["trends"][0]["amount"], 3.2)
        self.assertEqual(data["stressBands90"]["missing"], 58)
        self.assertEqual(data["checks"]["ambiguousRaw"], 1)
        self.assertEqual(data["coverage"]["hrvMs"]["count"], 31)
        self.assertEqual(data["coverage"]["steps"]["minimum"], 0)
        self.assertEqual(data["log"]["historyComplete"], 1)
        self.assertEqual(data["diary"]["flags"], dict(syncPending=1, computing=1))
        self.assertEqual(data["diary"]["rows"][-8]["bedEstimate"], 0)
        self.assertEqual(data["diary"]["rows"][-1]["measures"]["charge"]["change"], 3)
        self.assertEqual(len(data["nights"]), 5)
        self.assertEqual(data["nights"][0]["beatCount"], 601)
        self.assertEqual(data["nights"][0]["rejected"], 1)
        self.assertLess(data["nights"][2]["heartCoverage"], 100)
        self.assertEqual(len(data["workouts"]), 8)
        self.assertEqual(len(data["channels"]), 3)
        self.assertEqual(len(data["battery"]), 15)
        self.assertGreater(data["diary"]["summary"]["comparedMornings"], 10)

    def test_repaired_alias_and_other_transports_stay_separate(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript("""
            CREATE TABLE pairedDevice(id, brand, model, status);
            INSERT INTO pairedDevice VALUES('active','WHOOP','5.0','active');
            INSERT INTO pairedDevice VALUES('my-whoop','WHOOP','WHOOP','inactive');
            INSERT INTO pairedDevice VALUES('other','WHOOP','4.0','inactive');
            CREATE TABLE rrInterval(deviceId,ts,rrMs,srcChannel,tsSuspect,ord,seq);
            INSERT INTO rrInterval VALUES('my-whoop',60,650,NULL,0,0,0);
            INSERT INTO rrInterval VALUES('other',55,700,8,0,0,0);
            INSERT INTO rrInterval VALUES('other',60,710,9,0,0,0);
            INSERT INTO rrInterval VALUES('other',61,720,NULL,0,0,0);
            INSERT INTO rrInterval VALUES('other',3655,950,9,0,0,0);
            INSERT INTO rrInterval VALUES('other',3656,980,10,0,0,0);
            INSERT INTO rrInterval VALUES('ring',60,720,2,0,0,0);
            INSERT INTO rrInterval VALUES('ring',62,930,1,0,0,0);
            INSERT INTO rrInterval VALUES('ring',64,940,4,0,0,0);
        """)
        read = lab["night_intervals"]
        self.assertEqual(read(db, "my-whoop", 60, 120), [])
        self.assertEqual(read(db, "other", 60, 4000), [950])
        self.assertEqual(read(db, "ring", 60, 120), [940])

    def test_repeated_reports_never_count_backfills_or_revisions_as_new_mornings(self):
        now = json.loads(demo(self.root).with_suffix(".json").read_text())
        compare = full["compare_exports"]
        duplicate = compare(now, now)
        self.assertEqual(duplicate["freshMornings"], 0)
        older = json.loads(json.dumps(now))
        older["through"] = older["throughCheckIn"] = "2026-01-24"
        older["diary"]["rows"] = older["diary"]["rows"][:-7]
        older["daily"] = {d: r for d, r in older["daily"].items() if d <= "2026-01-24"}
        older["daily"]["2026-01-20"]["steps"] = 111
        older["daily"].pop("2026-01-19")
        older["diary"]["rows"].pop(-2)
        older["diary"]["rows"][5]["measures"]["charge"]["rating"] = 0
        changed = compare(older, now)
        self.assertEqual(changed["freshMornings"], 7)
        self.assertEqual(changed["completedDays"], 6)
        self.assertEqual(changed["correctedMornings"], 1)
        self.assertEqual(changed["lateMornings"], 1)
        self.assertEqual(changed["revisedReadings"]["steps"]["changed"], 1)
        self.assertEqual(changed["revisedReadings"]["steps"]["added"], 1)
        self.assertEqual(changed["byBuild"][str(BUILD)]["charge"]["tested"], 5)
        self.assertEqual(changed["byBuild"][str(BUILD)]["rest"]["tested"], 4)
        with self.assertRaises(ValueError):
            compare(now, older)
        with self.assertRaises(ValueError):
            compare(dict(older, demonstration=False), now)
        unverified = dict(now, checks=dict(now["checks"], comparison="different"))
        self.assertEqual(compare(older, unverified)["byBuild"], {})
        for row in older["diary"]["rows"]:
            row["capturedAt"] += 1
        with self.assertRaises(ValueError):
            compare(older, now)

    def test_context_change_withholds_differences_and_retains_history(self):
        data = json.loads(demo(self.root, interrupted=True).with_suffix(".json").read_text())
        self.assertFalse(data["checks"]["changesAvailable"])
        self.assertNotIn("change", data["diary"]["rows"][-1]["measures"]["charge"])
        self.assertIn("saved", data["diary"]["rows"][-1]["measures"]["charge"])

    def test_second_strap_and_partial_history_across_days(self):
        def second(db, lab_data):
            other = TOKEN + "2"
            db.execute("INSERT INTO pairedDevice VALUES (?, 'WHOOP', '5.0', ?)", (other, TOKEN))
            # An overlapping reading agrees numerically with the screen. An older
            # partial day exists only in storage. Neither determines ownership.
            current = lab_data["dailyReview"][0]
            db.execute("INSERT INTO dailyMetric VALUES (?,?,?,?)", (current["day"], current["charge"], 0, other))
            db.execute("INSERT INTO dailyMetric VALUES ('2026-01-29',33,0,?)", (other,))
            db.execute("INSERT INTO dailyMetric VALUES ('2026-02-05',66,4,?)", (other,))
            del lab_data["dailyReview"][2]["charge"]
            for n in range(3):
                ts = int((BASE - timedelta(days=n)).timestamp()) - 15_000
                db.execute("INSERT INTO hrSample VALUES (?,?,60)", (ts, other))
                db.execute("INSERT INTO rrInterval VALUES (?,?,800,5,0,0,0)", (ts, other))
                db.execute("INSERT INTO scoreInputProvenance VALUES (?,?,'recovery')",
                           (other, lab_data["dailyReview"][n]["day"]))

        page = demo(self.root, change=second)
        result = json.loads(page.with_suffix(".json").read_text())
        self.assertNotIn(TOKEN, page.read_text() + page.with_suffix(".json").read_text())
        self.assertIn("Stored values by source", page.read_text())
        self.assertNotIn("charge", result["daily"]["2026-01-29"])
        self.assertEqual(result["storedDaily"]["2026-01-31"]["charge"], result["daily"]["2026-01-31"]["charge"])
        self.assertNotIn("effort", result["storedDaily"]["2026-01-31"])
        self.assertNotIn("charge", result["storedDaily"]["2026-01-30"])
        alias = next(s["source"] for s in result["streams"] if s["stream"] == "hrSample" and s["count"] == 3)
        self.assertTrue(all(n["source"] != alias for n in result["nights"]))
        self.assertEqual(result["nights"][0]["beatCount"], 601)
        sources = result["storedSources"]
        self.assertEqual(len(sources), 2)
        self.assertEqual(sources[alias]["rows"]["2026-01-31"]["effort"], 0)
        self.assertNotIn("2026-02-05", sources[alias]["rows"])
        self.assertEqual(sources[alias]["comparison"]["charge"],
                         dict(same=1, different=1, noDisplayValue=1))
        self.assertEqual(next(s["days"] for s in result["provenance"] if s["source"] == alias), 3)

    def test_pending_history_never_counts_as_verified_fresh_evidence(self):
        def pending(db, lab_data):
            lab_data["transfer"]["end"]["historyPendingSync"] = True

        pending_data = json.loads(demo(self.root, change=pending).with_suffix(".json").read_text())
        self.assertEqual(pending_data["checks"]["comparison"], "matches")
        self.assertFalse(pending_data["checks"]["changesAvailable"])
        follow = full["compare_exports"](pending_data, pending_data)
        self.assertFalse(follow["verifiedTotals"])
        self.assertFalse(follow["byBuild"])
        self.assertFalse(follow["revisedReadings"])
        self.assertTrue(all(not v["comparison"] for v in pending_data["storedSources"].values()))

    def test_ai_evidence_tracks_duplicates_gaps_sources_and_unknown_time(self):
        def extra(db, data):
            second = TOKEN + "2"
            midnight = 1769817600  # 2026-01-31 UTC
            rows = [(midnight + i, second, 62) for i in (-10, 0, 0, 22, 180)]
            db.executemany("INSERT INTO hrSample VALUES (?,?,?)", rows + [(None, second, 51)])
            db.execute("INSERT INTO rrInterval VALUES (?,?,?,5,0,1,0)", (midnight, second, 820))

        page = demo(self.root, change=extra)
        index = page.with_name("evidence.json")
        brief = page.with_name("AI-REVIEW.md")
        report = json.loads(page.with_suffix(".json").read_bytes())
        for path in (index, brief):
            self.assertTrue(path.exists(), path.name)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertNotIn(TOKEN, path.read_text())
            self.assertNotIn(str(self.root), path.read_text())
        self.assertIn("review.json", brief.read_text())
        evidence = json.loads(index.read_bytes())
        self.assertEqual(evidence["input"]["reviewSha256"],
                         hashlib.sha256(page.with_suffix(".json").read_bytes()).hexdigest())
        self.assertIn("rrMs", evidence["schema"]["rrInterval"]["columns"])
        stream = next(s for s in report["streams"] if s["stream"] == "hrSample" and s["count"] == 6)
        key = stream["source"]
        data = evidence["utcSignals"]["hrSample"][key]
        self.assertEqual(data["invalidTimestamp"], 1)
        self.assertEqual(len(data["days"]), 2)
        last = data["days"]["2026-01-31"]
        self.assertEqual(last["rows"], 4)
        self.assertEqual(last["occupiedMinutes"], 2)
        self.assertEqual(last["repeatedSeconds"], 1)
        self.assertEqual(last["maxInternalGapSeconds"], 158)
        self.assertEqual(evidence["utcSignals"]["rrInterval"][key]["days"]["2026-01-31"]["suspect"], 1)
        self.assertEqual(evidence["signalsChecked"]["hrSample"], report["tables"]["hrSample"])
        self.assertTrue(evidence["demonstration"])

    def test_clock_transition_during_capture_preserves_utc_and_saved_answers(self):
        def offset(db, data):
            data["transfer"]["start"].update(utcOffsetMinutes=60)
            data["transfer"]["end"].update(utcOffsetMinutes=120)
            # Stored sensor seconds are independent of the export offset.
            db.execute("INSERT INTO hrSample VALUES (1769817599, ?, 70)", (TOKEN + "3",))
            db.execute("INSERT INTO hrSample VALUES (1769817600, ?, 70)", (TOKEN + "3",))

        page = demo(self.root, change=offset)
        r = json.loads(page.with_suffix(".json").read_bytes())
        self.assertFalse(r["checks"]["changesAvailable"])
        self.assertTrue(r["checks"]["offsetChanged"])
        self.assertEqual(r["checks"]["comparison"], "matches")
        self.assertIn("saved", r["diary"]["rows"][-1]["measures"]["charge"])
        self.assertNotIn("change", r["diary"]["rows"][-1]["measures"]["charge"])
        key = next(s["source"] for s in r["streams"] if s["stream"] == "hrSample" and s["count"] == 2)
        signals = json.loads(page.with_name("evidence.json").read_bytes())["utcSignals"]
        self.assertEqual(sorted(signals["hrSample"][key]["days"]), ["2026-01-30", "2026-01-31"])

    def test_display_rollover_during_export_blocks_only_the_later_comparison(self):
        def rollover(db, data):
            data["transfer"]["start"]["readingDay"] = "2026-01-30"
            data["transfer"]["end"]["readingDay"] = "2026-01-31"

        r = json.loads(demo(self.root, change=rollover).with_suffix(".json").read_bytes())
        self.assertFalse(r["checks"]["changesAvailable"])
        self.assertTrue(r["checks"]["readingDayChanged"])
        self.assertEqual(r["capture"]["start"]["readingDay"], "2026-01-30")
        self.assertEqual(r["diary"]["summary"]["comparedMornings"], 22)

    def test_device_windows_keep_overlaps_separate_and_drop_text(self):
        sensors = runpy.run_path(str(HERE / "ai-evidence.py"))
        device = self.root / "device.json"
        sample = dict(schema=1, format="noopU.device", build=str(BUILD), platform="iOS",
                      start=dict(unix=123.0, batteryPercent=0, thermal="serious", phoneName=TOKEN),
                      end=dict(unix=125.0, thermal="fair", protectedDataAvailable=False),
                      preparation=dict(backupMs=1150, diagnosticsMs=100, readingsMs=750, totalMs=2000),
                      metricKit=dict(windows=[
                          dict(startUnix=20, endUnix=39, cpuSeconds=2, mixedVersions=True, other=TOKEN),
                          dict(startUnix=10, endUnix=30, cpuSeconds=4, foregroundSeconds=1),
                          dict(startUnix=39, endUnix=40, hangs=0),
                      ], diagnostics=[dict(startUnix=10, endUnix=30, crashes=1, stack=TOKEN)]))
        source = sensors["runtime"]
        self.assertEqual(source(self.root, BUILD), {"available": False})
        device.write_bytes(raw(sample))
        r = source(self.root, BUILD)
        self.assertTrue(r["available"])
        self.assertEqual(r["overlaps"], 1)
        self.assertEqual(r["mixedVersionWindows"], 1)
        self.assertEqual(r["windows"][0]["cpuSeconds"], 4)
        self.assertEqual(r["start"]["batteryPercent"], 0)
        self.assertNotIn("batteryPercent", r["end"])
        self.assertNotIn(TOKEN, json.dumps(r))
        self.assertEqual(r["diagnostics"][0]["crashes"], 1)
        self.assertNotIn("crashes", r["windows"][0])
        with self.assertRaises(ValueError):
            source(self.root, BUILD + 1)
        sample.update(platform="macOS")
        sample.pop("metricKit")
        device.write_bytes(raw(sample))
        self.assertNotIn("windows", source(self.root, BUILD))

    def test_declared_device_evidence_cannot_disappear(self):
        def change(db, data):
            data["deviceEvidenceVersion"] = 1
        with self.assertRaisesRegex(ValueError, "device"):
            demo(self.root, change=change)

    def test_future_and_duplicate_are_withheld(self):
        def change(db, data):
            db.execute(
                "INSERT INTO journal SELECT * FROM journal WHERE deviceId='noop-journal' AND day='2026-01-31' LIMIT 1"
            )
            data["dailyReview"] += [
                dict(day="2026-01-30", steps=1),
                dict(day="2026-02-29", steps=1),
                dict(day="2026-02-01", steps=2),
            ]

        r = json.loads(demo(self.root, change=change).with_suffix(".json").read_text())
        self.assertEqual(r["checks"]["comparison"], "different")
        self.assertEqual(r["checks"]["withheldDates"], 2)
        self.assertNotIn("steps", r["daily"]["2026-01-30"])
        self.assertEqual(r["diary"]["rows"][-1]["status"], "incomplete")
        self.assertEqual(r["diary"]["rows"][-1]["measures"], {})

    def test_two_exports_make_one_fresh_week(self):
        page = paired_demo(self.root)
        self.assertIn("Since last review", page.read_text())
        period = json.loads(page.with_suffix(".json").read_bytes())["followUp"]
        self.assertTrue(period["verifiedTotals"])
        self.assertEqual(period["freshMornings"], 7)
        self.assertEqual(period["correctedMornings"], 0)
        self.assertEqual(period["byBuild"][str(BUILD)]["stress"]["tested"], 5)

    def test_broken_ambiguous_unindexed_and_unsafe_members(self):
        parts = fixture(self.root)
        for change in (
            lambda d: d.pop("meta.json"),
            lambda d: d.pop("export-index.json"),
            lambda d: d.update({"../oops": b"escaped"}),
            lambda d: d.update({"LAB.JSON": b"alias"}),
            lambda d: d.update({"report.txt": b"x" * len(d["report.txt"])}),
        ):
            p = pack(self.root, parts, change)
            with self.assertRaises(SystemExit):
                lab["unpack"](p)
            self.assertTrue(p.is_file())
            self.assertFalse(list((self.root / "private").iterdir()))
        self.assertFalse((self.root / "oops").exists())

    def test_failing_reader_leaves_only_the_original(self):
        for entries in (
            {"noop-backup.sqlite": b"broken database"},
            {"noop-backup.sqlite": b"broken database", "noop-backup.sqlite-journal": b"pending"},
        ):
            parts = fixture(self.root)
            parts["noop-backup.noopbak"] = zip_bytes(entries)
            original = pack(self.root, parts)
            with contextlib.redirect_stdout(io.StringIO()), self.assertRaises((sqlite3.Error, SystemExit)):
                lab["review"](original, 32, True, demonstration=True)
            self.assertTrue(original.is_file())
            self.assertEqual(list((self.root / "private").iterdir()), [])

    def test_legacy_and_latest_handoff(self):
        parts = fixture(self.root)
        parts["lab.json"] = b'{"schema":1}'
        p = pack(self.root, parts, indexed=False)
        self.assertTrue((lab["unpack"](p) / "backup/noop-backup.sqlite").is_file())
        (self.root / "noop-lab-260131-0800 2.zip").symlink_to(p)
        self.assertEqual(lab["latest_export"]((self.root,)), p)
        p2 = self.root / "noop-lab-260131-0801.zip"
        shutil.copy2(p, p2)
        with self.assertRaises(SystemExit):
            lab["latest_export"]((self.root,))

    def test_comparison_replayed_against_independent_calendar_lookup(self):
        for seed in range(128):
            history = reference["samples"](seed)
            records, answers = {}, {q: {} for q in QUESTIONS}
            for row in history.values():
                d, t = row["day"], row["now"]
                records[d] = dict(
                    build=row["build"],
                    manual=row["manual"],
                    updating=row["busy"],
                    capturedAt=t,
                    timing=row["timing"],
                    shownStart=t - 7200,
                    shownEnd=t - 900,
                    **dict(zip(("charge", "rest", "stress"), row["scores"])),
                )
                for k, rating in zip(QUESTIONS, row["ratings"]):
                    answers[k][d] = rating or None
            result = full["compare_mornings"](
                set(records),
                set(),
                records,
                answers,
                QUESTIONS,
                {},
                reference["TODAY"].date(),
                REFERENCE_BUILD,
                False,
                lab["spearman"],
            )
            self.assertEqual(result["summary"], reference["reference"](history), seed)
            for row in result["rows"]:
                for item in row["measures"].values():
                    self.assertTrue(all(d < row["day"] for d in item.get("neighborDays", [])))


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--preview":
        with tempfile.TemporaryDirectory() as tmp:
            p = paired_demo(Path(tmp))
            dest = Path(sys.argv[2])
            dest.mkdir(mode=0o700, parents=True)
            for file in p.parent.iterdir():
                shutil.copyfile(file, dest / file.name)
                (dest / file.name).chmod(0o600)
    else:
        unittest.main()
