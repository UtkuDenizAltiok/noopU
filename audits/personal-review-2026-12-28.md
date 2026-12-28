# Testing the morning review

**December 2026 · noopU 13.0.0 · iPhone 450 · Mac 206 and 207 · Android 565**

The [wearer guide](https://github.com/UtkuDenizAltiok/noopU/blob/main/docs/READINGS.md#morning-check-ins)
covers the controls. The [developer procedure](../features/lab.md#the-loop) covers the next private handoff.
All numerical examples below come from generated records, public studies or build tools.

## What is being tested

There are three questions. Did the signal arrive? Did the calculation use the right
interval and day? Does the result track how the wearer feels? The last question
cannot settle the first two. The [V3 framework](https://www.nature.com/articles/s41746-020-0260-4)
separates device performance, algorithm validation and clinical meaning.
[WHOOP describes measuring HRV during sleep with RMSSD](https://support.whoop.com/s/article/Heart-Rate-Variability-HRV-Insights-WHOOP-Metrics?language=en_US).
A common statistic doesn't establish identical beat selection, weights or calibration.

The [review by Saw and colleagues](https://pmc.ncbi.nlm.nih.gov/articles/PMC4789708/)
found frequent disagreement between objective measures and athletes' own experience.
The [single-item review](https://pubmed.ncbi.nlm.nih.gov/32991706/) describes varying
relationships across measures. Keep each rating separate. The [Consensus Sleep Diary](https://pubmed.ncbi.nlm.nih.gov/22294820/)
supports collecting prospective descriptions of sleep. The short optional questions
in noopU have no independent clinical validation.

## A comparison a wearer can repeat

Use [time series cross-validation](https://otexts.com/fpptr/tscv.html) with the
test morning excluded from its own history. Rebuild the comparison locally when the
Test Centre opens or an answer changes. The device saves the build with each new
journal snapshot. No new database table or network path is needed.

- Keep at most one complete native response per recorded civil day. Hold out each of
  the past 90 days in chronological order. The first 28 days of additional history
  can inform the first test. Neither daylight-saving changes nor a later move should
  change the distance between two journal dates.
- For Charge and feeling rested, Rest and sleep quality, and Stress and feeling
  relaxed, take the previous 28 days from the same build. Exclude manual entries,
  pending readings, changed sources, older snapshots without a build and missing
  pairs. A valid zero counts. A missing rating never trains a model. A saved
  answer can be retained when all of its scores have to be discarded.
- With seven earlier usable pairs, predict a rating using the median of those
  earlier ratings. Compare with the median among the five nearest earlier scores.
  Keep all ties for the fifth distance. A constant score always ties the usual
  prediction. Distance works for both high-is-good and low-is-good measures.
- Total the absolute errors and count closer, tied and farther predictions.
  Evaluate both on the same held mornings. A three-point miss counts three times
  as much as a one-point miss. This is a practical convention for an ordinal
  rating. The window sizes, minimum sample and neighbor count are engineering
  choices. None is a clinical or statistical significance threshold.
- The report never controls advice, writes a score or changes a sleep boundary.
  Existing same-day suggestions can still use the check-in directly. A changing
  work schedule, selective missing days, a replacement strap or a build change
  can make reports hard to compare. No dates or persistent wearer ID leave in the
  small file. Treat it as one snapshot. Do not construct a longitudinal series by
  adding overlapping totals.

The [Swift test driver](../tools/measurement-review/feedback.swift) creates actual
journal entries and passes them through the app reader and encoder. An [independent
Python reference](../tools/measurement-review/feedback.py) reconstructs earlier
days directly for every case. **128 generated histories, 16,287 entries and
11,023 held-out ratings** matched. These include reversals, constant scores,
sparse answers, leap day, wrong builds, invalid scores and absent history. With
five evenly repeating ratings and exactly corresponding scores, similar days
predicted every held rating. A random distribution can leave fewer than five
exact matches, even with a perfect mapping. The [Mac reader](../tools/review.py)
rejected 16 malformed envelopes and arithmetic errors. Counts can still reveal
an answer in small samples. Keep even this small report private.

## Timing, walking and incomplete data

Previously any imported sleep in a 15-day window could prevent the check-in from
looking for newer computed sleep. The diary now uses completed blocks, applies
import precedence separately for each wake date and excludes future or invalid
blocks before resolving sources. A gap cannot make two short periods clear the
three-hour cutoff. Only earlier nights inform the usual wake time. Rest uses
the same single-day lookup as the glance. The stable snapshot and the full
developer file use the native journal. The answer to an older optional timing
question cannot override a newer snapshot.

On iPhone, the last partial hour sometimes contains one complete 15-minute window.
The phone step count for that exact range is reused. Independent evidence requires
eight non-overlapping walking windows. A legacy fit attributed to a strap must
reproduce every qualifying counter difference, including the earliest. The median,
spread and ratio thresholds stay fixed. [WHOOP's step evaluation](https://www.whoop.com/us/en/thelocker/how-whoop-counts-steps/)
uses an independent reference. The phone can be left behind. A comparison with
the phone cannot establish step accuracy.

The [full-file reader](../tools/lab.py) uses a separate private folder on each
extraction. It rejects ambiguous archive paths and mixed backups. It limits diary
lookups to native rows when the source column exists and withholds conflicting
retrospective values. Twelve tests include old exports, repeated names and
conflicting sources. It now computes a whole-session diagnostic with the same
range, local median, minimum beat count and time-gap rules as the shipped analyzer.
A whole-session result can legitimately differ from a value based on short windows.
The [independent diagnostic](../tools/measurement-review/diagnostics.py) and optimized
Swift agreed on 2,079 sequences, including 1,942 with a numeric result. A six-second
jump and a rejected middle interval both break the pair. Same-second samples can
remain adjacent.

## A split night across a clock change

The [calendar reference](../tools/measurement-review/split-sleep.py) generates two
pieces, each shorter than three hours. Include 3,599, 3,600, 5,399 and 5,400 second
gaps. Count recorded duration without the gap. Test a corrected start ten minutes
later than the original. Compare the offset at the first piece to the offset at
wake. Test both pieces separately as explicit naps in the [Swift harness](../tools/measurement-review/split-sleep.swift).
Rows with different midpoint assumptions are different test cases for the same
time span. These are threshold probes, so the counts cannot estimate prevalence.

| Scenario | Paired cases | Wake date changed | Group changed | Step day eligibility changed | Eligibility changed by onset edit |
|---|---:|---:|---:|---:|---:|
| Six daylight-saving transitions | 5,088 | 0 | 0 | 0 | 1,128 |
| Tokyo to Los Angeles | 4,608 | 3,264 | 1,344 | 1,194 | 648 |
| Honolulu to Kiritimati | 4,608 | 4,608 | 0 | 0 | 799 |
| London to Denver | 4,608 | 1,344 | 1,344 | 1,322 | 648 |

The six changes are spring and autumn 2025 in New York, Berlin and Lord Howe.
Only intervals that actually cross the transition are included. For those cases
the named wall clock agreed with the single wake offset. Travel is a comparison
of two time zones for the same instants. There is no inferred time of travel.
The 24-hour difference is particularly useful. Every date moved and the decision
remained identical. A date alone cannot identify the original saved step interval.

The 18,912 named pairs supplement 36,864 earlier fixed-offset pairs. All 130,464
selector rows, 391,392 order and onset checks, and 260,928 explicit-nap checks
passed. Retain the current step-day rule. Historical fixes still need the source,
original bounds and recorded day on both platforms.

## Heartbeat filter cost

The four neighbors around an interior beat can be split into pairs. The larger
of the pair minima and smaller of the pair maxima are the two middle values, in
either order. Their mean yields the same median. Keep only the previous surviving
index to decide adjacency. The ends still use the smaller neighborhood. Preserve
the original rules for rejected beats and delivery gaps on both platforms.

[Benchmark](../tools/measurement-review/cleaning.swift) on the same Mac, optimized
Swift, 36,000 generated intervals, 30 calls in each of nine batches, median time
per call. These are isolated calculation costs. No battery, whole-app or Android
timing was measured.

| Calculation | Build 449 | Build 450 |
|---|---:|---:|
| Clean intervals | 2.412 ms | 0.209 ms |
| Timed analysis | 2.581 ms | 0.381 ms |

The 59,049 combinations at and around the rejection boundaries retained the same
intervals and adjacency digest `fc6391cd94e61805`. Deliberately substituting the
smaller pair minimum in a disposable copy yielded `51ff209079cbb749`. The [earlier
timing experiment](beat-timing-2026-12-28.md#repeat-the-checks) reproduced the
42-group public ECG hash and MMASH results. All 771 SDNN-index replay lines retained
the [earlier reference digest](measurement-review-2026-12-28.md). The [Android branch check](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52378887841)
reported 6,875 tests with six skipped and no errors or failures.

## Release checks

The first full check rejected the changed signature of an existing sleep function.
Restoring the original interface and putting the diary cutoff behind a separate helper
preserved the known pair. The approved derived refresh changed only function and pair
counts and hashes. The 288 prior findings did not increase. In a local negative control,
six tests detected deliberately broken capture, coverage, comparison, sharing and walk
behavior. All three file hashes matched the originals after restoration.

Full verification at `49b8899a1` passed 651 storage, 2,225 analysis, 327 import,
127 parity governance and 2,619 Mac app tests as reported, with one import and two
app tests skipped. The iPhone simulator build, localization, comment lint, presentation
and release generator checks passed. The isolated Release package was compiled from
`1d62c8bcf`. Only the two prepared AltStore byte counts changed before the final
verification.

A first simulator walk matched the time shown in Sleep and the check-in question.
A 449-to-450 installation on a disposable phone retained the exact content hashes
of 1,360 generated rows across six tables before installation, after installation
and after relaunch. This included three journal entries without a build field.
An additional temporary launch route presented the real developer card with 21
newly seeded mornings. Its count included 22 lifetime answers. The report had
19 mornings with scores and answers, with 12 comparisons after the first seven.
The manual and updating entries were correctly excluded.

The first German preview clipped the two check-in controls. A conservative
[single-line check](../tools/measurement-review/labels.swift) with the standard
17-point semibold system font caught 20 of the 30 labels over 211 points across
the three actions and ten languages. Shorter translations and **Answer now**
brought all below that test limit. It is an early warning check. Actual wrapping,
display zoom, larger type and system font fallback still need visual review.

The final isolated build from `7d856d3f6` contained all 30 expected strings.
After reconciling its size, the complete verification suite passed again on
`bc2e030cf`. A second 449-to-450 upgrade on the smaller iPhone SE simulator
retained all 1,360 generated rows. The English light and German dark previews
showed the full answer and summary buttons with the expected counts. The preview
route exists only in a temporary copy. Neither the route nor the synthetic
records ship in the release.

A capacity cancellation on a hosted Mac can happen before checkout. The other
seven package suites ran separately from an archive of the verified source.
They reported 1,354 additional tests, one skipped, no failures. Backfill compiled
as a build-only target. All eleven jobs in [Swift Packages CI](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52387240948)
passed after retries for runner capacity. Neither the iPhone simulation nor the
Mac tests establish anything about the accuracy of a particular strap.

## Mac follow-up

The shared card and an existing macOS sheet implementation both compiled in 206,
but only the iOS app attached the presenter to its root. A new [presentation
check](https://github.com/UtkuDenizAltiok/noopU/blob/main/Tools/test_presentation.py)
observed zero Mac presenters. Mac 207 attaches the existing sheet to the main
window when setup, terms and the changelog are complete. No second presenter is
attached to the menu bar. A test exercises all 16 combinations. Disabling the
update gate locally failed that test. The original source hash was restored.

The [Mac window probe](../tools/measurement-review/mac-diary.sh) uses the real
ContentView and presenter with a [synthetic store and sheet](../tools/measurement-review/mac-diary.swift)
in an off-screen AppKit window. It observed one morning prompt and one manual
presentation in separate runs. No sheet appeared in the inactive, disabled,
onboarding, pending consent or changelog cases. The full suite passed on
`b02b9e083`, including 2,620 Mac tests reported with two skips and no failures.

## Public builds

[Run 52391126483](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52391126483)
published 450, 206 and 565 from `bc2e030cf`. At `412d5c7f8` only the two size
fields had changed. The 25,825,413-byte IPA, the universal Mac ZIP, both APKs
and the Lift Log template matched the staged outputs and public hashes. Both
repository names resolved to the same downloads and feed. This check also covered
the new sharing label in all ten languages.

[Run 52401418620](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52401418620)
published Mac 207 and rebuilt the other packages from
[`b02b9e083`](https://github.com/UtkuDenizAltiok/noopU/commit/b02b9e08334dec369e986adfceba7f7f17a7022c).
The iPhone and Android code did not change in the Mac follow-up. Both release
runs needed an iOS retry after no runner was assigned. Only GitHub-built packages
were published. The [final target](https://github.com/UtkuDenizAltiok/noopU/commit/2bfb9726a37e6561273cf47f3daffd4d808dce30)
changes only the two size entries in the feed. Keep the existing app and account.

| Public file | Bytes | SHA-256 |
|---|---:|---|
| `NOOP-android-debug-v13.0.0.apk` | 31,871,356 | `601020d103e88b457a31fff94eb6746e4992e20dea32153911a338f70906a3f8` |
| `NOOP-android-v13.0.0.apk` | 22,655,149 | `ff577c09da106da9f20bde03781250c9b293ea975bd3faa0fab0803f1c0ca1c0` |
| `NOOP-ios-unsigned-v13.0.0.ipa` | 25,825,532 | `d95a9a78eaeb1928c5de6aadd9586640a7ca1af3fb5d44a946d9cf7fa0e20269` |
| `NOOP-macos-v13.0.0.zip` | 35,543,697 | `12f57c50c272c499f8ad80c7368a2dc744dca151a077eb2e8133053e38f9f09e` |
| `lift-log-program-template.xlsx` | 9,468 | `d00da3bfe23ddaf6c1ca5c97c95579285212bb157db1393c8ff93f3baf1cccee` |

All five public downloads matched the source build artifacts or tracked template
under both repository names. The release title, notes, build source, tag, public
AltStore source, nine pages and nine images were verified. The iPhone app and
widget retained the expected identifiers and group. Both Apple packages passed
signature checks. The universal Mac binary includes Intel and Apple silicon.
All 30 check-in controls in each Apple package matched their catalog entries.

## Reproduction

Run one build at a time from the app checkout. The first command prepares the
optimized Swift objects used in the other checks. The ECG and MMASH replay needs
the public collections described in the [timing study](beat-timing-2026-12-28.md).

```bash
bash dist/tools/measurement-review/run.sh
bash dist/tools/measurement-review/mac-diary.sh
python3.12 -I dist/tools/test_lab.py
python3.12 -I dist/tools/night-lab/test_replay.py
python3.12 -I dist/tools/measurement-review/intervals.py
```

Two unanswered questions need real hardware. A fresh period of WHOOP 5.0 history
has to be checked independently of the live pulse. The effect on battery life needs
measured strap discharge and phone energy under comparable conditions.
