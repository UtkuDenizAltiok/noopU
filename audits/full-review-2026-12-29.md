# noopU release and data review

29 December 2026 · noopU 13 · Apple 451 and 208 · Android 565

## Where the delays came from

This review reconciled Git history, packaged binaries, workflow attempts, job steps,
runner assignments, annotations and local test logs. The historical window is
25–29 December UTC, through [the previous release](https://github.com/UtkuDenizAltiok/noopU/commit/2bfb9726a37e6561273cf47f3daffd4d808dce30),
before this update was sent. Count a workflow once regardless of retries.

- **106 runs.** All 75 on main eventually passed. Of 31 branch runs, 24 passed
  and seven failed. The Android failures deserved individual investigation.
- **21 earlier main attempts** failed while 55 jobs waited for a Mac. For each,
  the runner name was absent, the step list empty and the annotation explicitly
  identified an unassigned runner. A missing step alone is insufficient evidence.
- **The most recent seven failed attempts** accounted for 25 of those unassigned
  jobs. Workflow elapsed times overlap. Adding the rows below would overstate
  total waiting time.

| Workflow | Elapsed from creation through success | Earlier attempts without a runner | Final result |
|---|---:|---|---|
| [Swift packages on 49b8899](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52387240948) | 137.6 min | 9, 7, 4, 2 and 1 jobs | Eleven passed on attempt 6 |
| [iPhone 450 and Mac 206](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52391126483) | 48.6 min | iOS job | Published on attempt 2 |
| [iPhone 450 and Mac 207](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52401418620) | 41.5 min | iOS job | Published on attempt 2 |

The prior release ran twice because the Mac screen could save a request yet
lacked a route to present the questionnaire. The repair in Mac 207 was correct.
The missing screen test should have been run before the first release. An earlier
local packaging probe also used an invalid architecture check. The working
fallback reads `lipo -archs` and checks both slice names. Neither fallback replaced
the hosted packages. Rechecked all five downloads, the update feed, app and widget,
old repository redirects, nine pages and nine images before changing anything.

### Android development failures

These are branch results. The later green commit in each row is an ancestor of
the released main branch. The checks include tests designed to expose the earlier
behavior, incorrect expectations, an instrumentation size limit, and an external
download failure. There is no basis for dismissing every failure as infrastructure.

| Earlier run | What needed checking | Later success |
|---|---|---|
| [51826740833](https://github.com/UtkuDenizAltiok/noopU/actions/runs/51826740833) and [51828225861](https://github.com/UtkuDenizAltiok/noopU/actions/runs/51828225861) | Instrumented method size and separation of sleep reconciliation | [bb78652a](https://github.com/UtkuDenizAltiok/noopU/actions/runs/51829099283) |
| [51841967573](https://github.com/UtkuDenizAltiok/noopU/actions/runs/51841967573) and [51843489779](https://github.com/UtkuDenizAltiok/noopU/actions/runs/51843489779) | Heart history invalidation, Stress sources and widget refresh | [192c41dd](https://github.com/UtkuDenizAltiok/noopU/actions/runs/51844479410) |
| [52138031725](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52138031725) | Widget query scope across aliases | [185bc37c](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52139361490) |
| [52154909020](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52154909020) | Four Readiness cases plus twelve dependency download failures in unrelated tests | [ce4a5d4f](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52156309781) |
| [52176632921](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52176632921) | Renamed diagnostics, bonding and heart data checks | [6f75f36b](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52178314331) |

### Preventing repetition

The [batch driver](https://github.com/UtkuDenizAltiok/noopU/blob/main/Tools/check-swift-packages.sh)
asks for one Mac for the eight packages and three tools. It builds in a fresh
scratch directory for every project and runs each available test target. Backfill
has no test target. Failures are collected and fail the job after the remaining
checks. Tests simulated failures in both a package and a tool. The local run
passed all eleven. This reduces allocation requests from eleven to one. A
serial run can take longer when the original fleet is idle. GitHub documents the
[standard Intel runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
and [macOS 26 labels](https://blog.github.com/changelog/2026-02-26-macos-26-is-now-generally-available-for-github-hosted-runners/).
The iPhone device architecture is unchanged. The Mac package still includes
Apple silicon and Intel.

The new [read-only tool](../tools/check-runs.py) observes a single main revision
and only prints status changes. It identifies missing workflows, unsuccessful
steps and unassigned jobs separately. It never dispatches a run, retries a job
or modifies notification settings. See the [release procedure](../WORKFLOW.md#4-public-builds-for-android-macos-and-iphone).

### Results for this release

The [new batch](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133486)
completed all eleven projects on the first attempt in 25 minutes 26 seconds,
including checkout. The earlier run took 2 hours 17 minutes 33 seconds.
This measures one pair of runs. Runner availability and processor type also
changed, so the difference cannot predict the next build time.

[Android](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133445)
reported 6,875 tests, six skipped and zero failures or errors. No Kotlin code
or Android version changed. The release builder checked both APK signatures.
Compared against the previous published APKs, all 1,180 regular and 1,192 debug
entries had identical contents. The public signing certificates matched for
both. The debug archive matched byte for byte. The regular archive differed
as a container. The download checksums identify the current files.

[Source checks](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133369),
[translations](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133406)
and [Python checks](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133291)
passed on the same revision. The latter ran 234 capture tests with one skip,
50 repository acceptance tests, two interval preservation tests and 186 tool tests.

## Test Centre and accessibility

On a small phone the white primary label did not have enough contrast against
mint. The baseline test failed on 15 of 26 combinations. The shared Apple button
now uses dark ink on mint and switches ink with the fill on blue and critical
actions. An opaque custom color is evaluated against both black and white.
The test resolves the actual label and fill in light and dark appearances.
It uses [relative luminance](https://www.w3.org/WAI/WCAG22/Techniques/general/G18)
and the [4.5 to 1 normal text target](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html).
This covers enabled, resting filled actions. Other screen elements require
separate accessibility checks.

| Fill | Original contrast | New contrast |
|---|---:|---:|
| Mint, light | 3.55 | 5.48 |
| Mint, dark | 1.66 | 11.69 |
| Blue, dark | 2.76 | 7.04 |
| Critical, dark | 3.44 | 5.66 |
| Critical, classic dark | 3.95 | 4.93 |

All 26 combinations passed, including white, three mid-greys, blue and yellow
custom colors. All 139 StrandDesign tests passed. The three Test Centre
buttons passed the 211-point width check in ten languages. The full report
is the primary action. The totals-only summary is still separate.

## Data safety

A checkpoint before compression does not keep a live database fixed until the
ZIP finishes. SQLite describes the [online backup API](https://sqlite.org/backup.html)
and [risks of copying a live file](https://sqlite.org/howtocorrupt.html). The Apple
writer now pins a read transaction, snapshots the database in batches, checks
the copy and stages the archive before replacing an existing save. This requires
temporary space for the snapshot and archive. A failed save leaves the earlier
copy in place. The settings and live diagnostic probes are collected separately.
Those observations can change while the backup is being prepared.

Generated tests kept a committed WAL row, excluded an open transaction and preserved
a previous file on a simulated out-of-space failure. Copying the base file alone,
removing the destination early and converting chart days through UTC each made
the corresponding test fail. The source was restored and the focused suite
passed all 40 tests. Separate negative controls broke the inventory digest, omitted Charge, suppressed non-finite counts and removed a capture reason. All four were detected. The first local serialization test also exposed a Foundation
exception for an unsupported object. The writer now validates representability
before encoding. Non-finite values are counted and become null. Zero remains zero.

Each full report uses a separate staging directory and is checked for required
entries and lengths. The reader checks ZIP structure, names, inventory membership,
lengths, SHA-256 and database consistency. It extracts to a new private directory
and opens the self-contained database read-only. The unencrypted original contains
sensitive history. Checksums protect against accidental damage. Neither file should
be published. Temporary staging, permanent user saves and the private review
folder have independent lifetimes.

## Apple checks

Two complete local verification runs passed. The second included the label change.
The full suite covered 651 store tests, 2,225 analytics tests, 327 import tests
and 2,627 app tests. The import count includes one optional Xiaomi test that
requires a separate export. The app count includes a second Xiaomi test and
an iOS file protection test that cannot run on macOS. All three were skipped.
There were no other skips in those suites and no failures. App data and
permissions were left alone. The iPhone simulator and isolated device Release
builds succeeded. The latter includes the widget and omits Watch from the
sideload package.

All 127 parity governance checks passed on clean source. The ledger, ratchet,
documentation and translation checks passed. The original app still has compiler
warnings including older SwiftUI and concurrency APIs. Changed sources emitted
no new warnings in the isolated Release build. The seven Mac window cases passed.
The automatic and manual paths opened exactly once. Inactive, disabled, terms,
setup and update screens kept the questionnaire out of the way.

### Simulator upgrade and export

A freshly created small phone running 450 received the unmodified build 451
over the existing installation. Before, after installation and after launch,
all six source tables had identical sorted row hashes. Counts were 120 daily,
790 series, 120 sleep sessions, 87 workouts, 123 journal and 120 Apple daily
rows. The 1,360 rows and widget survived. The check passed twice, including
after adjusting contrast.

A separate disposable debug copy supplied only a preview route and a call
to the real exporter. The on-device ZIP contained 120 resolved days, 30 chart
ranges, 120 sleep sessions, 87 workouts and 186 journal rows after test entries
were added. The app and independent reader agreed on 22 answered mornings.
One was from another build, one manual and one unsettled. The remaining 19
had at least one pair and 12 could be evaluated. An unavailable Bluetooth source
was flagged on the simulator. The reader correctly withheld changes between
save and export. The generated fixture tested the successful comparison path.

Inspected the English light and German dark export screens, the optional
summary, first-use guide, Today, Sleep, Trends and automatic morning prompt.
Today and Sleep agreed on Rest. The check-in asked about the same sleep times
as the Sleep detail. Trends used the two recorded days of the week and
withheld the week comparison. All simulations used generated histories.

## Feedback and measurements

The [full review](../features/lab.md#full-private-review-on-the-mac) produces
standalone HTML and JSON. It separates saved answers, resolved later scores,
raw streams, selected beat channels and changes during capture. The automatic
comparison uses the previous 28 days on the same build. Each question needs seven
usable earlier pairs. Compare the usual median against five nearest scores
including ties. Keep the current answer out of both predictions. A rating
measures experience. It cannot validate a sensor or diagnose a condition.

- The app, the private reader and the independent calendar calculation agreed on
  128 generated histories, 16,287 entries and 11,023 held-out ratings.
- Overlapping files can be compared explicitly using `--previous`. In two generated
  exports seven days apart, the reader separated seven new mornings, five stable
  entries, six completed days and a missing Rest rating. Replaying the same file
  yielded zero new mornings. Edited answers, earlier insertions, a source switch
  and unverified totals were tested separately.
- The [month-scale test](../tools/measurement-review/report-scale.py) generated
  892,800 heart samples and 892,800 beat intervals. The complete report returned
  31 nights, 28,799 usable pairs per night and the expected whole-night result of
  20 ms on every night. Restoring the old 30-night limit failed this control.
  Reading the 9,241,702-byte archive and writing the outputs took 2.485 seconds
  in one test on a Mac. Actual devices and data distributions will differ.
- The reader rejected incomplete and damaged reports. The tests distinguish missing
  from zero, old builds, duplicate answers, future dates, an interrupted transfer,
  repeated time stamps, symlinks, older exports and raw free text. Negative controls
  failed with invalid comparison windows and disabled file checks.
- A generated re-pairing exposed an old alias where the private reader could have
  included unlabelled intervals. The reader now follows the active WHOOP 5 source
  guard. It checks WHOOP 4 hourly priority and separates optical channels. The
  stored score calculation is unchanged.
- Replayed the interval filter on 59,049 generated inputs. The independent timed
  check matched 2,079 series, 1,942 with numeric results. The 771-line public ECG
  replay and the timing experiment retained their previous digests. The latter
  includes 15 eligible MMASH sessions. See the [datasets and limits](beat-timing-2026-12-28.md).
- Repeated readiness, step calibration, clock, workout, formatting, sleep and Stress
  checks. The paired comparisons covered 86,457 sleep windows, 29,240 workout dates,
  66,574 numeric labels and 2,880 Rest cases. HRV, radio, firmware, alarm and training
  rules were left unchanged. Compare [the previous measurement work](measurement-review-2026-12-28.md)
  and [the limits of personal comparisons](personal-review-2026-12-28.md).
