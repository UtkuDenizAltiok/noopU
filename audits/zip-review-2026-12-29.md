# Can a reviewer start from one ZIP?

29 December 2026 · Engineering checks with generated data

The private export needs to answer two separate questions. What could a reviewer
reconstruct from the file? What would still require the person, the hardware or
an independent measurement? Keep the original ZIP private. See the
[review procedure](../features/ai-review.md).

## What the first attempt missed

The iPhone 453 simulator export held 120 days, 120 sleep sessions, 87 workouts
and 22 morning check-ins. It reported a live Bluetooth source and an App Store
build. The device record said simulator. Both heart and beat tables were empty.
The scores and diary could be checked, but a reviewer could not reproduce one
heartbeat. A missing preferences file left the saved settings unknown.

The app now records simulator and demo context, and only labels a live connection
when one exists. A connected device cannot establish where older samples came
from. An imported personal record stays private in a simulation. The reviewer
also checks the device flag on earlier exports, even when older labels conflict.

The new `review-map.json` lists the rows and columns in the exact SQLite snapshot
selected for the backup. A test commits an additional record during the export.
The live store advances while the inventory and archived database agree. An
ordinary backup does not run the inventory pass. The map also explains timestamps,
the local day, settings presence, joins and the published source revision. The
reviewer checks the map against the database, build and capture metadata.

## An independent reading

A fresh Python process receives a blank working directory containing only
`incoming.zip`. Its analysis program uses the standard library, with no project
imports, earlier report or answer key. The parent holds the expected results and
compares them with the independent reading and the full private reviewer. The
small independent program is a regression test for generated files. It cannot
measure how a particular AI service will interpret an archive.

| Generated case | Result |
|---|---|
| A 32-day diary with five recorded sleep sessions and eight workouts | Identified eight differences between saved and later Charge and one answer with a pending sync. The differences were deliberately introduced. |
| 2,079 heart rows and 3,024 beat intervals | Counts agreed. Five suspect beat timestamps were retained for inspection. |
| A second source and a concurrent beat channel | An observation on one could no longer conceal a break on another. The SQL check recovered the gap across midnight independently. |
| Missing day between observations | The source index reported an 87,020-second gap. A separate source with one row had no measurable gap. |
| Three iOS metric windows, one mixed build | Flagged one overlap. Kept a 0% phone reading separate from an unavailable reading. |
| A second report after seven mornings | One revision to an older day, seven fresh mornings and six complete new days. No earlier morning was counted twice. |
| Text, negative and out-of-range timestamps | All three counted as invalid for each stream. Only the two valid timestamps set the date bounds. The text stayed out of the derived review. |
| A changed byte after indexing | Both readers rejected the input. |
| A rewritten inventory and valid outer checksums | The full reader rejected inconsistent counts, columns, build, simulator flags and settings presence. File hashes alone cannot authenticate an export. |

## Heart coverage and cost

The reader formerly ignored the optical fallback in the app's
[heart-rate read](https://github.com/UtkuDenizAltiok/noopU/blob/main/Packages/WhoopStore/Sources/WhoopStore/Reads.swift).
It now follows measured-first precedence at each second, within the same source,
and separates optical-only minutes. A set-based reference agreed in 216 generated
cases including repeated times, device overlap, partial minutes and the session
boundary. The report distinguishes gaps between channels, across UTC dates and
inside a sleep session. It also indexes hourly Apple steps.

The ordered coverage scan replaced three variable-length Python lists. Over
43,200 heart observations it returned 720 occupied minutes and a one-second
largest gap in both implementations. Three warm measurements with `tracemalloc`
gave median peak allocations of 2,776,624 and 1,340 bytes for the old and new
coverage routines. This measures Python allocations inside that function only.
It excludes SQLite buffers and the rest of the reader.

A 31-night load test used 892,800 heart readings and 892,800 beat intervals.
All 31 sessions had 480 measured minutes, 28,800 beats, 28,799 adjacent pairs,
one-second maximum gaps and the expected 20 ms diagnostic RMSSD. One full
reading of the final 9,243,970-byte indexed test ZIP took 4.884 seconds on
the test Mac during another build. Time varies with hardware and workload. The result cannot predict phone
battery use, Bluetooth reliability or accuracy on a wrist.

## Upgrade and review from the app

The 453 to 454 upgrade compared per-table hashes over 120 daily rows, 790
series rows, 120 sleep sessions, 87 workouts, 123 journal rows and 120 Apple
day summaries. All 1,360 generated rows were identical before installation,
after installation and after launch. The installed app retained the widget.
The English light and dark and German dark report screens displayed the
privacy warning, export action and diary counts.

Additional generated answers were inserted in the disposable simulator after
the upgrade. The actual export had eight entries. Both readers found the same
37 tables, 120 days and 22 check-ins. The app and private reviewer independently
counted 19 eligible paired mornings and 12 comparisons. One answer came from
an earlier build, one was manual and one was pending.

The simulator reported a sync error in both snapshots. In this case the reader
preserved the original answers and withheld comparisons with later scores.
`checks.changeBlockers` records the exact two fields. There were no raw heart,
optical heart or beat rows or iOS performance windows. The duplicate-source
guard withheld two ambiguous raw values. None of these observations can
establish how the app behaves with a paired strap.

The isolated iPhone build and full app verification passed. The Swift suites
ran 651 storage, 2,228 analytics, 327 import and 2,631 Mac app tests successfully.
The 127 parity tests, seven Mac check-in routes, measurement probes, 186
core Python tests, 233 capture tests and 65 handbook tests passed too.
The import and Mac suites each skipped an optional full Xiaomi export. The Mac
also skipped an iOS file protection test. The iPhone simulator exercised the
writer but did not expose protection attributes. The capture suite had no
historical WHOOP 4 database for its optional integration test. Keep these
separate from checks on generated records. No private inputs were required.

## Public release

[Run 52555638991](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52555638991) produced the iPhone 454 IPA,
Mac 211 universal ZIP and both Android 566 packages. The first Mac job
had no assigned runner, no steps and an explicit hosted capacity message.
The first Android and iPhone jobs succeeded. After those jobs finished,
one failed-job retry obtained a Mac and published the complete release.
All published application binaries came from the hosted run. The separately
verified universal reserve stayed outside the release.

The [source commit](https://github.com/UtkuDenizAltiok/noopU/commit/766bf566edc33b40f0d766ea786d3a9e709f773b) is embedded in both Apple
apps. The [final feed](https://github.com/UtkuDenizAltiok/noopU/commit/78df7a06070fbd64cc6171ad34b1e6205feea3a0) changed only the two size
fields to 25,977,585 bytes. The rolling tag and release target subsequently advanced to the
[guide update](https://github.com/UtkuDenizAltiok/noopU/commit/99017a212614a71ae4c3b74cd960bc59c354047b).
All five downloads and the feed stayed byte-identical. The Android build number stayed at 566. The debug APK and
Lift Log template matched the previous files byte for byte. The regular
APK had a different archive digest but identical filenames and uncompressed
entry contents, including its executable code.

The public download checks matched all five SHA-256 digests with the build
outputs. They also checked package identities, the widget and shared group,
Mac architectures, signatures, the German export label, the feed, release
notes, documentation, nine images and the previous repository links. The
Apple build logs showed no compiler or linker warnings. Kotlin reused its
build cache. The [earlier compiler audit](compiler-and-skips-2026-12-29.md)
covers the fresh Kotlin compilation and separate Android tests.

## Repeat with invented data

From the app checkout, use Python 3.12 with the handbook available as `dist`.

```sh
python3.12 -I dist/tools/test_zip_handoff.py
python3.12 -I dist/tools/test_lab.py
python3.12 -I dist/tools/test_full_review.py
python3.12 -I dist/tools/measurement-review/report-scale.py
```

The [simulator upgrade](../WORKFLOW.md#2-verification) also exercises the
export made by the app. The temporary test route is excluded from the release.
No scores, thresholds, pairing rules or radio timings changed.
