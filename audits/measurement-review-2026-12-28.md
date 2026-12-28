# From NOOP 13 to noopU

**28 December 2026 · iPhone 449 · Mac 205 · Android 564**

The purpose of the review was to find a wrong reading that can look convincing, or work
that can be avoided while keeping the same result. The comparisons below use synthetic
records and public annotations. They test software behavior. They cannot establish accuracy
on a particular wrist, battery life on a phone, or equivalence with a proprietary score.

[Reading guide](https://github.com/UtkuDenizAltiok/noopU/blob/main/docs/READINGS.md) ·
[Checks and timing programs](../tools/measurement-review/) ·
[Short HRV checks and LOOPØ 0.12.1](beat-timing-2026-12-28.md) ·
[Previous review including Loop0](dated-readiness-2026-12-27.md)

## Replaying late data

[WHOOP describes steps as a motion estimate](https://www.whoop.com/us/en/thelocker/how-whoop-counts-steps/).
Two calculations on the same stored samples should agree even if the phone received them
in a different order. [Cycle dates](https://developer.whoop.com/docs/developing/user-data/cycle/)
and calendar dates can have different boundaries.

The [replacement test](../tools/step-window/replacement.swift) goes through the actual Apple
cycle reader with a fresh in-memory store. It compares a reused calculation with a fresh one
after each change. The devices learn separate divisors of 1.25 and 1.50. Until the second walk
is complete its scale falls back to the manual setting. With both fits the total is 12,800.
With both manual it is 17,600. The synthetic walks also cross a counter wrap.

| Change after an earlier read | What to expect |
| --- | --- |
| The last sample of the preceding UTC date arrives | A continuous walking sequence now qualifies. The displayed total moves from 12,800 to 12,808. |
| A sample is already stored exactly at the exclusive end | Keep 12,808. One second later the count rises to 12,810 without another insert. |
| An optical heart series fills an empty period | The example Effort estimate rises from 0 to approximately 43.11. |
| A direct heart series covers the same seconds | The direct samples take precedence, even when their contribution to Effort is zero. |

The earlier path missed four comparisons. The corrected path agrees throughout.
An old 26-day calibration control remains in place. No old daily values were scaled in bulk.
A new divisor cannot establish which source, coverage or scale an earlier value used.

The [query check](../tools/measurement-review/queries.py) compares Swift and Kotlin query
fragments with independent in-memory results over 4,096 cases for each of three reads.
The [SQLite query planner](https://sqlite.org/optoverview.html) can use sorted indexes
for range lookups. A count and a last timestamp still cannot distinguish every conceivable
same-size overwrite. A change in source or a replaced database invalidates the dependent
foreground view. Keep this limitation in mind in future cache changes.

## Beat intervals

The fast path keeps input order when timestamps are already sorted. An out-of-order stream
still needs a [stable sort](https://forums.swift.org/t/accepted-se-0372-document-sorting-as-stable/60425).
Several intervals can share a whole-second timestamp. Their order matters. The optimized
[control](../tools/measurement-review/oracle.sh) covers 3,721 vectors with digest
`9223cd978b8f4ce1`. Both platforms check the same answer.

The [annotation replay](../tools/measurement-review/ecg.swift) used PhysioNet’s
[54 normal sinus rhythm RR records](https://physionet.org/content/nsr2db/1.0.0/),
[18 normal sinus rhythm ECG records](https://physionet.org/content/nsrdb/1.0.0/) and
[48 arrhythmia records](https://physionet.org/content/mitdb/1.0.0/). It takes consecutive
normal annotations only and divides each file into windows of up to eight hours. For each
of 257 windows it uses the original sequence, removes the first 30 seconds of each five
minutes, then separately presents the second half before the first. All **771** SDNN-index
outputs, including unavailable results and floating-point bit patterns, match build 448.
Only the computation changed. ECG annotations cannot validate wrist beat detection.
The datasets stay outside the repository.

## What a reading means

- **Charge.** Point changes require a locally calculated score, matching inputs and a
  replay within `1e-9`. Each line removes a single input from that replay. The effects
  need not add up. Keep imported readings available even when there is no local explanation.
  [WHOOP’s recovery data](https://developer.whoop.com/docs/developing/user-data/recovery/)
  describes the score it supplies and the fields alongside it. Those fields alone do not
  establish how an individual result was calculated.
- **Health.** HRV, resting heart rate and breathing checks respect the selected reading date.
  A Gregorian reference accepts 2,617 of 4,158 candidates through 1 March 2100, with a
  squared-position sum of 9,560,663,876. This includes invalid dates and leap centuries.
  Prefer an available current temperature to an old one in a preferred representation.
  Unverified optical oxygen estimates stay out of the range verdict. Even purpose-built
  [pulse oximeters have limitations](https://www.fda.gov/medical-devices/products-and-medical-procedures/pulse-oximeters).
- **Stress.** An earlier import can change the personal daytime curve even if today’s data
  is unchanged. Morning Stress is a separate comparison. A
  [standardized difference](https://docs.scipy.org/doc/scipy/reference/generated/scipy.stats.zscore.html)
  requires a usable spread. Retain the existing population standard deviation and floor of
  0.0001. Only a contributing heart-rate or HRV comparison may produce a new score.
  A real midpoint, a saved zero and a saved 1.5 all remain possible. The independent
  [Python check](../tools/measurement-review/morning-stress.py), optimized Swift and the
  Android tests use 4,096 cases. The old code supplied 1,200 unsupported midpoints.
  All 2,896 comparable or saved results survive, including 1,536 saved values. The digest
  changed from `2532007731697866904` to `11258669518077553456`. This is a calculation
  guard. [Wearable HRV and perceived stress](https://pubmed.ncbi.nlm.nih.gov/35925662/)
  measure different things. [Activity affects the signal](https://pubmed.ncbi.nlm.nih.gov/42710527/).
  A graph cannot establish what someone feels.
- **Sleep.** Take up to 30 distinct recorded nights, through the reading date. The displayed
  mean uses exactly the bars. In the boundary example, an extra short night had pulled
  the mean down to 470.32 minutes while the visible bars all showed 480 minutes. The
  corrected mean is 480. Debt keeps its separate 14-night history. [Multi-night sleep
  assessments](https://pubmed.ncbi.nlm.nih.gov/27707448/) depend on sampling. Thirty is
  a presentation choice. Across 4,096 synthetic histories, 86,457 bar observations and
  the associated summaries agreed (`678c47949d1196b4`). On an evenly spaced daily series, chart slots extend half a day
  past the centers of the outside bars so both ends have the same width.
- **Effort.** Update a live workout by finalizing intervals as samples arrive and
  re-evaluating the provisional tail. The full calculation remains the reference.
  Edwards and Banister cases agree on 3,680 prefixes including gaps (`95f52ff6f25b9cfd`).
  A longer effort on the [WHOOP Strain scale](https://www.whoop.com/us/en/thelocker/how-does-whoop-strain-work-101/)
  cannot be reconstructed by changing the display units here. On noopU’s own short scale,
  67.68 rounds directly to 14.2. Rounding to 68 first would produce 14.3. For all 10,001
  hundredths from 0 to 100 the independent integer check finds zero disagreements, down
  from seven.

## Dates, comparisons and screenshots

Use a local calendar when choosing days. [ZoneInfo](https://docs.python.org/3/library/zoneinfo.html)
is an independent check on the boundaries returned by the platforms. On Android the
[start of a local day](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/time/LocalDate.html#atStartOfDay(java.time.ZoneId))
can be later than midnight.

| Review | Reproduction and result |
| --- | --- |
| Day boundary | Move to the new date at 04:00 local time while respecting a completed early sleep. For 561,408 quarter-hours across eight zones in 2024–25, subtracting four hours of elapsed time missed 80 dates. The wall-clock selection matched all dates (`f73dd7932a09d17b`). The separate widget fixture checked 10,080 cases. |
| Training period | Weekly Effort comparisons require a completed local day with both Charge and Effort. A comparison needs three usable days. A direction alone does not imply success. The 2,000-week run found 3,994 eligible pairs (`dab1bd5a11375d96`). |
| Workout log | The last seven days include today and six earlier dates. All 29,240 intervals for five spans, eight zones and two full years matched the independent endpoints (`403b812391c6b920`). Test a skipped midnight in Santiago. An empty period can widen. Name the actual period. |
| Precision | Apply a single rounding step after conversion. A 25,601-label comparison found 1,280 differences from decimal half-up and 1,028 from localized Foundation output. The new digit checks agree on 66,574 cases including values on either side of a tie, both signs and unavailable inputs (`b0917b9cdfb2f6fb`). See [Apple rounding](https://developer.apple.com/documentation/swift/floatingpointroundingrule/tonearestorawayfromzero) and [Java formatting](https://docs.oracle.com/en/java/javase/21/docs/api/java.base/java/util/Formatter.html). |
| Small text | Check 22 reading labels and ten widget labels on standard light and dark surfaces against [WCAG’s contrast reference](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) of 4.5 to 1. Appearance, background images, larger text and assistive technology still warrant device checks. |

The Monday gallery was also a functional test. The only night had Charge 49, Effort 34
and imported Rest 93. The weekly view showed 91 because it recalculated the daily row.
The chart already had the resolved per-day scores. The week and shared recap now take
that same series. A synthetic test with a second set of inputs produced a local 87.16
even while the real series was pending. The corrected summary waits, accepts 93, and
reads 82 after a same-date correction. A subsequent zero is included, yielding 46.5
for the original 93 and zero. The corrected simulator capture shows 49, 34 and 93.

On Android, two full requests on Today for the Rest tile and sparkline became one
shared date window. Its lower bound covers both the graph and the carry allowance.
Stored-series changes are observed only while subscribed. The daily fallback continues
to use the repository’s source precedence. A raw change in the number of days is
insufficient to identify a repaired or replaced night.

The latest carry check covers 2,880 combinations of ten possible dates, two selection
states and twelve possible current and earlier values. Unknown inputs include missing,
negative, non-finite and out-of-scale readings. [The calendar reference](../tools/measurement-review/rest-carry.py)
and optimized Swift agree on digest `501908126`. A future day cannot displace yesterday.
Zero and 100 remain usable. No database row is changed by this display filter.

## A split night after a clock change

The step day and the date on Today answer separate questions. The default step day
begins at main sleep. In this test the two recorded sleep intervals are unchanged.
Only the single UTC offset supplied at the next calculation changes.

| Clock used for the same timestamps | First part | Second part | Counts as one main sleep |
| --- | --- | --- | --- |
| UTC−05 | 08:00–09:30 | 10:30–12:00 | Yes |
| UTC−04 | 09:00–10:30 | 11:30–13:00 | No |
| UTC−05 again | 08:00–09:30 | 10:30–12:00 | Yes |

Neither 90-minute part reaches the three-hour minimum on its own. The app can
join two parts with a gap of at least 60 and less than 90 minutes if the second part
starts in its overnight window. Here 10:30 qualifies and 11:30 misses the 11:00
cutoff. The gap counts for grouping only. A 59-minute 59-second gap joined on both
clocks. A 90-minute gap joined on neither. A learned midpoint of 10:00 did not
change the result.

The [database replay](../tools/step-window/split-recovery.swift) writes generated
sessions and the step-day marker into fresh memory. The real Apple recovery reader
accepted, rejected, then accepted the original marker. Those reads did not change
the marker. A second pass holds the detector output fixed, runs the production
calculator and passes its marker choices through the store's single-day transaction.
Rescoring removed and restored the derived boundary, with both underlying sleep rows
unchanged. Actual travel on a phone still needs separate evidence.

Across [36,864 paired cases](../tools/measurement-review/split-sleep.py), 2,784
changed whether the two segments joined and 2,976 changed eligibility for the step
day. Those counts overlap. In 602 eligibility changes the supplied habitual midpoint
originally matched exactly. The [Apple check](../tools/measurement-review/split-sleep.swift)
agreed with the independent reference on all 73,728 evaluations, including reversed
input order and an onset correction. Labelling either fragment a nap excluded it in
all 147,456 checks. Two offsets a full day apart kept the same time-of-day decision.
This grid deliberately concentrates at thresholds. Its proportions do not estimate
the prevalence of a problem. It tests a different offset at replay and keeps the
offset fixed within each pass.

The persisted sleep rows used here carry timestamps and edits. They cannot establish
the original time zone. [Apple](https://github.com/UtkuDenizAltiok/noopU/blob/9d2c91a234275b7e773a4f35382563eacde8d9e8/Strand/Data/DayCycleIntelligenceIntegration.swift)
and [Android](https://github.com/UtkuDenizAltiok/noopU/blob/9d2c91a234275b7e773a4f35382563eacde8d9e8/android/app/src/main/java/com/noop/analytics/DayCycleIntelligenceIntegration.kt)
both supply a single offset to the selector. Android was inspected for this case.
The numbers above are from Swift and Python only. Before changing this behavior,
distinguish an offset change within the same zone from travel, new evidence and a
manual edit. Preserve a genuine nap. Never infer a historical time zone from the
device's current location or a single derived marker.

## Timing on this Mac

These are elapsed milliseconds for a computation on synthetic inputs in an optimized
build. Each column uses the median of three alternating runs. The store test takes
seven batches per run and the week test uses nine batches of 80 calls. The workout test
times the sequence of live updates, including the running average. Use the same machine
and inputs when comparing revisions.

| Computation | 448 reference, ms | 449 path, ms |
| --- | ---: | ---: |
| Step timestamp coverage, 86,400 samples | 3.823 | 0.035 |
| Cycle heart input check, 86,400 readings | 3.031 | 1.689 |
| Already ordered intervals, 28,800 rows | 0.137 | 0.016 |
| SDNN index, same intervals | 4.025 | 2.381 |
| SDNN index, sparse windows | 0.316 | 0.196 |
| Weekly summary, 20,000 values | 0.143 | 0.028 |
| Running Edwards calculation, 7,200 arrivals | 150.036 | 0.224 |
| Running Banister calculation, 7,200 arrivals | 214.038 | 0.415 |

The timing programs are [bench.swift](../tools/measurement-review/bench.swift),
[workout.swift](../tools/measurement-review/workout.swift) and
[weekly.swift](../tools/measurement-review/weekly.swift). The 7,200-arrival
checksums match at `4b84d2a65daa6a9e` and `efe29b7e9b622f55` respectively. The
separate chart RMSSD task took 17.729 and 17.365 ms. Treat that small difference as
inconclusive. An additional 20-hour [moving-window check](../tools/step-window/cycle-time.swift)
with 72,000 samples took 32.828 ms and 1.765 ms for a cached refresh respectively.
Both returned 6,000 steps and 51.96 Effort. None of these timings measure Bluetooth,
screen drawing or energy.

The [live session replay](../tools/measurement-review/session.swift) demonstrates
that repeating an old sample can delay a stale-data cue. Actual delivery cadence and
background haptics still need a strap. Leave F18 and coaching timing open.

## Private reports and updating

An explicit Copy action is separate from preparing and sharing an archive. Apple copies
use [local-only pasteboard options](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/localonly)
with a two-minute expiry. Android marks sensitive text according to its
[clipboard guidance](https://developer.android.com/privacy-and-security/risks/secure-clipboard-handling).
These measures do not make a shared file safe for a public issue. The release points
to private reporting for a security problem. Use synthetic reproductions.

An in-place simulator installation from 448 to the renamed 449 kept **1,350** synthetic
records through the first relaunch. The counts were 120 daily, 790 series, 120 sleep,
80 workouts, 120 journal and 120 Apple daily records. The [test](../tools/demo-upgrade.sh)
is separate from signing or re-signing on an actual phone. Preserve the app’s identifiers,
widget group, backup keys, Android variants and `NOOP-` direct download filenames.
Older update checks used the previous repository name and title. For the first update
use the [installation guide](https://github.com/UtkuDenizAltiok/noopU/blob/main/docs/INSTALL.md).
Keep the original app installed and open noopU after the update.

## What was tested

The [application source](https://github.com/UtkuDenizAltiok/noopU/commit/9d2c91a234275b7e773a4f35382563eacde8d9e8)
built successfully for iOS Simulator, iPhone Release and a universal Mac Release.
The iPhone gallery used generated history. The two Android variants ran through
GitHub Actions. There was no Android emulator, physical phone, live band or test of
re-signing with a personal account.

| Suite at that revision | Passed | Skipped | Failed |
| --- | ---: | ---: | ---: |
| Apple storage package | 651 | 0 | 0 |
| Apple analytics package | 2,224 | 0 | 0 |
| Apple imports package | 326 | 1 | 0 |
| Mac application tests | 2,611 | 2 | 0 |
| [Android JVM tests](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52212863782) | 6,868 | 6 | 0 |
| **Total for these suites** | **12,680** | **9** | **0** |

Two Apple skips need an optional Xiaomi export. The third checks file protection on
iOS. Separate runs of the same tests on hosted runners are excluded from the count.
The cross-platform check covered 276 Swift and 245 Kotlin files. It found no additions
to the 288 existing review items. This does not imply every platform difference has
been resolved.

### Checking continuity across the rename

Both Android packages from 564 use the same public testing certificate as their 563
counterparts. The comparison used the encoded signer certificates from the
[APK v2 signing blocks](https://source.android.com/docs/security/features/apksigning/v2).
The [build workflow](https://github.com/UtkuDenizAltiok/noopU/blob/9d2c91a234275b7e773a4f35382563eacde8d9e8/.github/workflows/fork-testing-build.yml)
also checks signatures with Android's verifier and checks the labels and build number.
A public testing key can be used by anyone. Matching it is useful for update
compatibility. Download from the owner's release and compare the whole file with its
published digest. Regular and Debug still have separate histories.

### Local build privacy

A local development build passed signing and contained the expected filenames yet
embedded a home path in the executable. It stayed on the build computer. A new
[isolated iPhone build](../tools/isolated-iphone.py) exports committed source and
uses temporary build folders outside the home directory. Its output passed the same
app and widget checks and contained no path below `/Users/`. The
[public archive check](../tools/public-release.py) now searches inside ZIP members
on the producing Mac. [Tests](../tools/test_builder_paths.py) include a widget, a
nested framework, UTF-16 and a match spanning a read boundary. This check targets the
current home path. Continue to review names, examples, images and all public files.

## Published files

[GitHub run 52214351197](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52214351197)
published the four applications from `9d2c91a23` and kept the existing workbook.
The first three iPhone jobs had no available Mac and ran zero steps. Only the
affected jobs were retried. The fourth built, signed for sideloading and uploaded
the iPhone app with its widget. No local package was uploaded. The Mac ZIP is
universal, ad hoc signed and unnotarized. The iPhone IPA requires personal
re-signing. The public testing key on Android remains a reason to verify the
source of the download.

| Package on 28 December 2026 | Bytes | SHA-256 |
| --- | ---: | --- |
| iPhone 449 | 25,790,032 | `4b93dd5f6f21699a7547fb3c92c38b1e1d636d0b2db4bb91f391c1dd63f4a0ba` |
| Mac 205 | 35,343,897 | `cbd43a46f6105429b0ece3aadd412e3e06c3ec75478d0acfc4ed70f2205cbf2f` |
| Android 564 | 22,653,969 | `82803950827e55ad7614ebdf52d447ed75b54372280a69e1020e379c299011d8` |
| Android Debug 564 | 31,869,780 | `a34e8baa272582e4c8c4c04b7d936afe9e0e1139f441ca3494de418dfccffd3b` |
| Lift Log template | 9,468 | `d00da3bfe23ddaf6c1ca5c97c95579285212bb157db1393c8ff93f3baf1cccee` |

Use the hashes for this specific build. The [testing release](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest)
moves forward. The [feed correction](https://github.com/UtkuDenizAltiok/noopU/commit/b17d10b35)
changed only its two size fields. The [publication update](https://github.com/UtkuDenizAltiok/noopU/commit/67f54976ee0d9dfe33bb30ee66f6f77a4fab679b)
pinned corrected reader guides and moved the artwork after the downloads so the
app reads a 246-character introduction. The title and five digests are unchanged.
[Publication tests](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52225621404)
passed, including 183 core tooling tests.

At verification, the release target, tag and main all pointed to `67f54976e`.
Each of the five downloads matched its checked original through both the old
and the new project addresses. The two AltStore URLs served the same feed.
The nine public pages, app icon, six simulator images and two banners matched
their sources. All ten Apple localizations carried the introduction on iPhone
and Mac. All 390 widget strings matched the catalog. The two APKs contained
both introduction strings for each of the nine Android resource sets. This
checks packaged resources. Live locale selection still depends on the device.

## Repeating the public controls

From the app checkout run `bash dist/tools/measurement-review/run.sh` after the
other Apple jobs finish. This builds the optimized libraries using six synthetic nights.
It checks step coverage including all 5,406 one-sample losses, duplicates and late fills,
the replacement cycle, split nights, date and SQL references, reading digests, workout updates and
a live coaching replay. It needs no phone or owner data.

Use `compile.sh` in the same directory to compile a named source to a temporary path.
The benchmark switch `-D BASELINE` is for the 448 store. The comparison workout build
uses `-D INCREMENTAL`. ECG replay requires the three public annotation directories named
in the program. Do not put downloaded data or local recordings in either public branch.

With all three collections present, run this separately from the synthetic suite.

```bash
(
    set -eu
    replay=$(mktemp -d)
    trap 'rm -rf "$replay"' EXIT
    bash dist/tools/measurement-review/compile.sh ecg "$replay/check" dist/tools/ecg-annotations/Annotations.swift
    "$replay/check" > "$replay/results.tsv"
    wc -l "$replay/results.tsv"
    shasum -a 256 "$replay/results.tsv"
)
```

The 448 reference and final optimized 449 replay both produced 771 lines with SHA-256
`f7dce0958d45af5778eb337877acce286dca2939bf1c1d925e86d74debfd9765` on the test Mac.
