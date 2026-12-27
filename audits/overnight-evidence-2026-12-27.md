# What can NOOP say after a gap?

27 December 2026. Apple and Android. The checks here use public recordings and synthetic cases. They measure what the software does with known inputs. A physical WHOOP 5.0 was unavailable.

## What happens when adjacent rows are distant beats?

RMSSD summarizes differences between successive beat intervals. NOOP already excluded pairs spanning an interval removed by its filters. A hole in delivery had no row to remove. For example, 20 readings at 800 ms, a 40-second gap, then 20 at 900 ms gave **16.01 ms** of apparent variation even though each run was constant. The corrected answer is **0 ms**. Isolated readings with no usable pair return no RMSSD or pNN50.

The change is confined to the pair mask. Whole-second timestamps can be shared by a batch. NOOP retains the recorded ordering through five seconds, breaking comparisons across longer gaps and clock reversals. Five seconds is a conservative engineering allowance for batching on top of the 2,000 ms upper interval filter, not a physiological cutoff. The method cannot detect every missing beat. Untimed spot readings retain their existing behavior. The filter, clean sample count, mean, SDNN, minimum beat count, recovery weights and sleep-stage model did not change.

The rule is applied to the nightly five-minute windows, the rolling graph, daytime series, diagnostics and Apple Shortcut export. Daytime HRV remains disabled as an input to the personal daytime stress score. The same rule is used in the [night lab](../tools/night-lab/README.md). Its independent filter and pair mask matched 2,000 of 2,000 synthetic windows. The separate breathing estimator matched on all 50 calls.

[Effects of Missing Data on Heart Rate Variability Metrics](https://www.mdpi.com/1424-8220/22/15/5774) distinguishes burst loss from scattered loss. Its findings support testing burst gaps without interpolating. They do not establish a universal threshold or prove the behavior of WHOOP firmware. [The smartwatch missing-data study](https://pubmed.ncbi.nlm.nih.gov/39993288/) also motivates checking missingness against intact recordings.

### Public reference and design

- PhysioNet [Normal Sinus Rhythm RR Interval Database 1.0.0](https://physionet.org/content/nsr2db/1.0.0/) (nsr2db), 54 long recordings with reviewed beat annotations at 128 Hz. 7,347 of 15,335 complete five-minute windows passed.
- Separate checks on [MIT-BIH Normal Sinus Rhythm 1.0.0](https://physionet.org/content/nsrdb/1.0.0/) (nsrdb, 128 Hz), 2,615 of 4,626 windows in 18 recordings, and [MIT-BIH Arrhythmia 1.0.0](https://physionet.org/content/mitdb/1.0.0/) (mitdb, 360 Hz), **only 28 of 288** windows in 9 of 48 recordings. That small subset cannot establish performance during arrhythmias.
- Attribution to the data contributors on the linked PhysioNet release pages, [PhysioNet](https://doi.org/10.1038/s44360-026-00096-z) and [Moody and Mark](https://doi.org/10.1109/51.932724) for MIT-BIH. [Open Data Commons Attribution 1.0](https://opendatacommons.org/licenses/by/1-0/). The study reads [WFDB annotations](https://physionet.org/physiotools/wag/annot-5.htm) only. No recordings are in the repository.
- Predefined nonoverlapping five-minute windows with at least 100 intervals, normal annotation tags throughout including the preceding beat, bounds covered to within two seconds, and every interval between 300 and 2,000 ms. Excluding even non-beat markers is deliberately conservative. The reference is the raw RMSSD of the complete annotated intervals before rounding. The app receives integer milliseconds and whole-second stamps. The second reference is the app on that complete window, isolating dropout error from the existing filter and rounding.
- Four deletion patterns with 10% or 20% missing time. After the first pass, repeated the **same** algorithm at 16 evenly spaced offsets per pattern to check sensitivity to timing. No threshold was fitted. Equal weight per recording with eligible windows. Repeated deletions are paired perturbations, not independent people or nights.
- The comparison uses a second calculation that preserves the original interval indices by inserting a rejected value at every deliberate break. The replay verifies the corrected result against that calculation and verifies the clean count, pNN50, and that every deletion boundary corresponds to a real loss in the original beat sequence.

### Results

All **9,990** intact windows were unchanged. Across 639,360 interrupted replays the old method compared 1,576,784 non-neighbor pairs. None of the eligible windows became unscorable in this experiment. The new approach tracked full-input NOOP more closely on average in all 12 comparisons and had lower absolute error against annotations in 9 of 12. The small losses were a single 60 s gap in nsrdb and the two 10% patterns in mitdb. The previous spurious upward jumps sometimes offset the underlying filter's negative bias. A better average absolute error does not guarantee an improvement on any one night.

Numbers are milliseconds, previous → revised. The last column counts recordings with lower mean absolute error (MAE) against the annotated reference. Complete controls have zero improvements by construction.

| Data | Gaps | MAE vs annotations | Signed bias | MAE vs intact app | Improved |
|---|---:|---:|---:|---:|---:|
| nsr2db | 0x0s | 0.936 → 0.936 | -0.913 → -0.913 | 0.000 → 0.000 | 0/54 |
| nsr2db | 1x30s | 1.364 → 1.304 | -0.730 → -0.925 | 0.574 → 0.486 | 46/54 |
| nsr2db | 5x6s | 1.531 → 1.264 | -0.275 → -0.930 | 0.819 → 0.435 | 46/54 |
| nsr2db | 1x60s | 1.630 → 1.570 | -0.698 → -0.941 | 0.888 → 0.797 | 45/54 |
| nsr2db | 3x20s | 1.692 → 1.485 | -0.329 → -0.935 | 0.998 → 0.703 | 46/54 |
| nsrdb | 0x0s | 3.975 → 3.975 | -3.957 → -3.957 | 0.000 → 0.000 | 0/18 |
| nsrdb | 1x30s | 4.379 → 4.372 | -3.790 → -3.969 | 0.746 → 0.686 | 10/18 |
| nsrdb | 5x6s | 4.439 → 4.316 | -3.326 → -3.995 | 0.928 → 0.584 | 11/18 |
| nsrdb | 1x60s | 4.649 → 4.655 | -3.766 → -3.980 | 1.177 → 1.124 | 10/18 |
| nsrdb | 3x20s | 4.591 → 4.539 | -3.409 → -3.984 | 1.169 → 0.948 | 10/18 |
| mitdb | 0x0s | 2.879 → 2.879 | -2.861 → -2.861 | 0.000 → 0.000 | 0/9 |
| mitdb | 1x30s | 2.988 → 3.022 | -2.725 → -2.844 | 0.564 → 0.524 | 4/9 |
| mitdb | 5x6s | 2.984 → 3.068 | -2.621 → -2.886 | 0.678 → 0.537 | 5/9 |
| mitdb | 1x60s | 3.103 → 3.097 | -2.723 → -2.832 | 0.894 → 0.821 | 6/9 |
| mitdb | 3x20s | 3.042 → 3.011 | -2.392 → -2.750 | 0.898 → 0.725 | 5/9 |

### Reproduce

From the app checkout with the handbook at `dist`. The download checks the three pinned manifests and all 120 annotation file digests. The count of 16 includes the original phase. Leave the environment variable unset to replay the first pass.

```sh
python3.12 -I dist/tools/ecg-annotations/fetch.py ../datasets nsr2db nsrdb mitdb
bash dist/tools/night-lab/run.sh --demo --count 6
NOOP_REPLAY_PHASES=16 bash dist/tools/hrv-gaps/run.sh --check-shipped
```

The optimized Swift oracle folds the exact four floating-point results and both counts for 3,072 generated series, including equal times, gaps, drops, short windows and reversed clocks. Swift and [Android CI](https://github.com/UtkuDenizAltiok/noop/actions/runs/52139361490) matched `4112186875927729467`. The original 480-night sweep test still compares the optimized window scan with an independent rescan. This does not characterize timing accuracy, skin contact, or optical artifacts on an actual replacement strap.


## How much workout time is supported?

A three-hour SQLite fixture starts with 3,600 seconds at 184 bpm and continues with 7,200 at 130 bpm. The next workout starts at the three-hour mark. At a fixed maximum of 200 bpm, build 446's 8,000-row limit lost **46 min 40 s** in the zone view and Simple weekly breakdown. The last minute could also borrow the first reading of the following workout. The corrected answer is 60 minutes in zone 5 and 120 in zone 2. A second fixture puts the hard section last. The former Effort fill scored it at zero. The corrected fill matches the complete calculation and its peak excludes the next workout.

Each workout uses its start and stops just before its end. Heart-rate samples with the same timestamp contribute at most once. The workout step counter uses both endpoint values so it can take the final difference. A detected workout reads the strap that recorded it. Manual workouts and imports can use the active and canonical data sources. Two cumulative step counters are never spliced together. Two simultaneous test straps reported 60 and 120 ticks. The old workout used the correct 60, and a missing owner yielded no strap count.

The zone calculation and missing Effort fill stream ascending pages of 8,192 readings, retaining the pending samples across page boundaries. A short page completes the scan. A failed page invalidates the result. A repeated sampling interval can support a hold of up to 60 seconds. Two neighboring intervals must agree within 10%. An unsupported gap carries at most the preceding confirmed interval or one second. These are engineering choices. Clock regularity alone cannot prove a strap was still worn. A long hole alone cannot satisfy the ten-minute evidence requirement for filling a missing Effort. Existing stored Effort values and daily score equations stay in place.

The [INTERLIVE review](https://doi.org/10.1007/s40279-024-02159-1) recommends accounting for sampling rate and excluding missing observations. It does not validate this local cadence detector. The [adult activity guideline](https://www.cdc.gov/physical-activity-basics/guidelines/adults.html) allows equivalent moderate and vigorous minutes. Simple mode already counted each vigorous minute twice. It now checks 150 against the unrounded total before displaying a checkmark. 147.5 minutes and 149 minutes 59 seconds both remain below goal. Heart rate is a proxy for intensity. An average-only estimate can obscure intervals and the app can miss activity outside workouts.

### Exercise reference replay

We used the reference chest ECG R peaks and timing headers from [Jarchi and Casson, Wrist PPG During Exercise, v1.0.0](https://physionet.org/content/wrist/1.0.0/) ([methods](https://doi.org/10.3390/data2010001), [PhysioNet](https://doi.org/10.1161/01.CIR.101.23.e215), [ODC-By 1.0](https://opendatacommons.org/licenses/by/1-0/)). Only 48,192 bytes of reference files were needed, plus the checksums. There were 19 recordings from eight participants, including walking, running and two cycling settings. The study aimed to capture a range of movements. Each complete second was assigned a rate based on the preceding five ECG intervals, yielding 6,697 reference seconds. The recorded wrist signal was unused.

For each scenario we shifted the start by 0 through 29 seconds and used illustrative display-zone maxima of 160, 180 and 200 bpm. That gives 1,710 comparisons per scenario. They overlap and are not independent observations. We compared six totals, including time below zone 1. Unmatched seconds equal the larger total minus the sum of the per-bin minima. Percentages divide pooled unmatched seconds by pooled reference time. In the dropout rows we excluded the deliberately absent seconds from the reference. The old calculation used the whole-record median interval. These short files never reached either platform's old row cap.

| Observation schedule | Old unmatched | Revised unmatched | Improved / worse out of 1,710 |
|---|---:|---:|---:|
| Every second | 0% | 0% | 0 / 0 |
| Every 30 seconds | 9.700% | 6.956% | 1,169 / 0 |
| 30 seconds then 1 second | 52.928% | 5.204% | 1,710 / 0 |
| 1 second then 30 seconds | 48.248% | 4.045% | 1,710 / 0 |
| 1 second with a 30-second hole | 0% | 0% | 0 / 0 |
| 30 seconds with one observation missing | 10.352% | 7.302% | 1,146 / 0 |
| Irregular 29–31 seconds | 9.134% | 6.808% | 1,114 / 257 |

At both cadence transitions the revised total covered exactly 100% of reference time, compared with 47.072% and 51.752%. There was still error in which zones got that time. In the irregular test the old rule credited 103.667% of available time. The revised rule credited 99.984%, with 257 comparisons worse on the allocation measure. Occasional cancellation between sampling error and extra seconds can improve a total accidentally. These figures evaluate software on simulated input schedules. They say nothing about the accuracy of the WHOOP optical sensor, detection of exercise, calories or physical fitness.

### Workout recovery and overhead

The previous Apple code encoded the full array of timestamp objects to JSON every second. The new single checkpoint keeps a count and encodes a consecutive reading as one byte. Pauses, timestamps that jump or repeat and wider pulse values use an explicit timestamp and bpm. Both platforms can read the old snapshot. No extra session file, database field, account or permission is needed. When testing downgrade paths, finish the workout before downgrading because older clients do not recognize the new in-progress format.

An optimized Mac replay of 3,600 one-second updates from 100–179 bpm included average, peak and live Effort, plus one final full restore. Reference and candidate both returned the original series, 139 bpm average, 179 bpm peak and 52.84 Effort. The final snapshot fell from 100,897 to 3,717 bytes. Cumulative encoding went from 181,836,966 to 6,900,366 bytes. Median elapsed time over three runs went from 4.624 s to 0.062 s. These numbers exclude preferences I/O, screen drawing, radio work and Android. They measure encoding work and payload sizes. No battery-life estimate follows from them.

Reproduce after building the release-mode analysis library from the code under test, from the app directory.

```sh
python3.12 -I dist/tools/ecg-annotations/fetch.py ../datasets wrist
bash dist/tools/night-lab/run.sh --demo --count 6
bash dist/tools/workout-clock/run.sh
bash dist/tools/workout-clock/checkpoint/run.sh
```

## What the screen can say after a disconnect

Pulse, connection, transfer completion, the day a score belongs to and the time NOOP painted the screen answer different questions. The Android replay goes from a quiet disconnect through midnight, a restart, an empty transfer and finally a real history fill. Pairing, redrawing a screen and restoring stored values cannot make a pulse current. An undated glance needs an observation on the day it displays. The dated watch view may still label a previous day. Measured zero Effort and missing Charge remain distinct.

The shared Swift and Kotlin fixture checks 10,080 combinations of dates, offsets, age and missing values. Other cases include the repeated hour at a clock change, a future timestamp, a switch of band, a corrected middle point in a graph whose count and last value stay constant, and a saved daily score that outlives the watch pulse. The Rest glance now reads the requested day directly. Reading a single day cannot establish an energy saving. A widget update can still arrive late because [WidgetKit](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date) and [Glance](https://developer.android.com/develop/ui/compose/glance/glance-app-widget) schedule work outside NOOP.

### First launch and reminders

On a clean temporary iOS 27 simulator the first launch was still blank at the 61-second capture. Samples showed waits for the notification service and the existing HealthKit authorization state. NOOP now performs those calls away from initial presentation and serializes reminder changes. Rapid opt-out and re-enable tests use delayed substitutes. Old requests are withdrawn once and the latest setting wins. The [Apple responsiveness guidance](https://developer.apple.com/documentation/xcode/improving-app-responsiveness) informed this check.

The first nonempty capture on another clean simulated phone arrived at 14 seconds. Relaunch captures were 5 seconds before and 6 seconds after. These are individual observations at discrete capture times under varying simulator load. They do not measure time to interaction, physical phone performance or permission delivery. No personal permissions were granted in the test.

## Other projects and primary sources

These are observations from the linked revisions. They informed test cases and review questions. This is a source review, without side-by-side runs of competing apps.

| Source | What stood out | How it informed this review |
|---|---|---|
| OpenStrap [time-domain HRV](https://github.com/OpenStrap/analytics/blob/1c00461205ff860c454cabd70f50d68a9a05aab5/lib/src/onehz/clinical/hrv_time.dart), [jitter caveats](https://github.com/OpenStrap/analytics/blob/1c00461205ff860c454cabd70f50d68a9a05aab5/lib/src/onehz/clinical/hrv_jitter_evidence.dart) and [coverage](https://github.com/OpenStrap/edge/blob/f1bfd8dd88ab9babca7c787951ece4001fd91551/lib/data/coverage_resolver.dart) | Distinct rules for measurement quality and which source covers a second | Preserve observed neighbors for HRV. Resolve the owner of a workout before looking at its pulse or steps. |
| OpenHoop [record gaps](https://github.com/DarioDML/OpenHoop/blob/7389a4531d205e41796beb08a2193b65dc294e02/packages/core/src/recordGaps.ts) and [readiness](https://github.com/DarioDML/OpenHoop/blob/7389a4531d205e41796beb08a2193b65dc294e02/packages/core/src/day/readiness.ts) | Accounts for uncertain missing records and carries a reason or coverage with a reading | Simulate real holes even in a successful transfer. Keep incomplete workout history visible as missing. |
| Meridian [daily source](https://github.com/adityaaravind/meridian/blob/26e0e8972cb7962e0a55781d166884fef43242f6/android/app/src/main/java/com/noop/ui/TodayProvenance.kt) and [Today](https://github.com/adityaaravind/meridian/blob/26e0e8972cb7962e0a55781d166884fef43242f6/android/app/src/main/java/com/noop/ui/AuraToday.kt) | Uses the source of the selected day and has an explicit empty cell | Test a band switch and distinguish an absent value from a real zero. |
| mova [Today plan](https://github.com/evoveotech/mova/blob/f81913922ffe1150d9c06621e309a8d5f6270e05/StrandiOS/Neo/TodayPlan.swift) | A reading has one place by default and the user's layout is respected | Keep Simple mode's existing layout and improve the evidence reaching it. |
| Aura [day strain](https://github.com/gdorgian/aura/blob/a39423b2b38b57a90c1f95a5515c7208f521acf7/Packages/StrandAnalytics/Sources/StrandAnalytics/DayStrainScorer.swift) and [effort feasibility](https://github.com/gdorgian/aura/blob/a39423b2b38b57a90c1f95a5515c7208f521acf7/Packages/StrandAnalytics/Sources/StrandAnalytics/EffortFeasibility.swift) | Time coverage and the feasibility of a planned effort matter | Test mixed cadence, interruptions, workout boundaries and rounding just below a goal. |
| NOOP Forge [live Effort](https://github.com/DX23876/noop_forge/blob/3780fb25447fef072c3df704b021fc8e3a02851d/Strand/Data/LiveEffortScore.swift), [morning advice](https://github.com/DX23876/noop_forge/blob/3780fb25447fef072c3df704b021fc8e3a02851d/Packages/StrandAnalytics/Sources/StrandAnalytics/MorningAdvice.swift) and [common snapshot](https://github.com/DX23876/noop_forge/blob/3780fb25447fef072c3df704b021fc8e3a02851d/Strand/Data/TrainingGuidanceReader.swift) | Shares inputs across views and reads a large bounded set of pulse samples | Cover long recordings with pages. Keep the common morning decision as a follow-up review item. |
| [Strap Lab](https://straplab.org/) | Public landing page describes firmware research | No support claims inferred. This work does not change firmware or test pairing against any firmware version. |

WHOOP describes [motion and placement in step counting](https://www.whoop.com/us/en/thelocker/how-whoop-counts-steps/), [overnight readings in Recovery](https://www.whoop.com/us/en/thelocker/podcast-40-whoop-recovery-maximize-readiness/) and distinct score states in the [developer API](https://developer.whoop.com/api/). These descriptions support checking measurement origin and deferred scores. They supply neither a reference implementation for NOOP nor a validation set for this device. The [six-device comparison](https://www.mdpi.com/1424-8220/22/16/6317) studied an earlier WHOOP generation. Its findings do not validate this app on a WHOOP 5.0.

## Next measurement question

In both readiness engines the selected day bounds the overnight baseline but the load calculation currently compacts all supplied rows. A historical view can therefore include a later workout. Missing dates can also pull an older workout into a window presented as seven days. First write matching failing tests with an explicit selected day, then a gap, duplicate rows, a missing current reading and a continuous control. Check the displayed time span as well as the value.

The [methodological critique](https://pubmed.ncbi.nlm.nih.gov/32502973/) cautions against prescribing load by a ratio. A [team-sport meta-analysis](https://pubmed.ncbi.nlm.nih.gov/42662491/) reports an association across studies with substantial heterogeneity. Neither establishes an individual injury probability for a particular NOOP user. Treat recent load as descriptive context. Review the current risk wording and show the strongest supported reason in Simple mode. Keep a person's approximate check-in separate from measured inputs.

### Reproduction before the readiness change

Run the following in the app checkout. The first command refreshes the optimized library from the current source. The second prints a report. Use the last command when evaluating a candidate fix. It must fail on the current engine.

```sh
bash dist/tools/night-lab/run.sh --demo --count 6
bash dist/tools/readiness-days/run.sh
bash dist/tools/readiness-days/run.sh --require-corrected
```

On the existing engine the same January 28 input moved from Balanced (ratio 1.000) to Strained (2.286) merely by appending seven subsequent days. The separate training model correctly ended on the selected date in both runs. A 21-day January block followed by seven March days still yielded 1.000. Dropping January 26 from the control likewise yielded 1.000 despite only two consecutive days at the end. Removing both overnight heart measurements on the selected day yielded Balanced from strain alone. A reversed, uninterrupted control preserved the result.

This is a synthetic reproduction on Swift. The Kotlin source has the same unbounded collection of strain rows. A mirrored failing test in Android CI is still needed. The existing `ReadinessTrainingLoadTests.testExplicitTodayIgnoresFutureTrainingRows` checks the separate training model, so extend coverage to `paired.readiness` as well. Check the carried date in the Coupled views and `MorningReadout.readiness`.

### Simple mode walkthrough on the release candidate

After full verification of `5b87740d0`, a fresh iPhone 17e simulator on iOS 27 ran with synthetic data and a morning clock. Inspected the introduction, Today, Sleep, Trends and the optional check-in. The overnight duration and need matched on Today and Sleep. The form offered an uncertain answer and a half-hour tolerance. The temporary simulator was removed.

One follow-up is visible without a band. In the fixture the Today card put “You're in a good spot for training” under “A normal training day.” Both lines describe the suggestion. Use the second line for the strongest supported reason from that same day. Check that the reason and action agree with the score being displayed, including when a prior Charge is dated, readings are absent, a sync is running or the indicators disagree. Leave the numbers in the existing detail view.
