# When a short HRV check and a night disagree

**28 December 2026 · noopU 449 · Public inputs and controlled timing changes**

A beat detected a little late makes one interval too long and the next too short.
Mean pulse can stay the same. RMSSD squares differences between consecutive intervals,
so the same timing error can be prominent in a short reading. **An unchanged beat
count cannot establish that the timing is accurate.** Use similar conditions to
compare spot readings. Review the overnight series on its own time scale.

## Revisiting LOOPØ

Thirteen commits followed the [first review](dated-readiness-2026-12-27.md#loopø-review).
[LOOPØ 0.12.1](https://github.com/Het-Bhavsar/loop0/blob/dcad66987ef99101ea2cccfa4a000bdb66a02e0e/CHANGELOG.md)
reports a [beat timing change](https://github.com/Het-Bhavsar/loop0/pull/5)
and a [correction to a sensor status](https://github.com/Het-Bhavsar/loop0/pull/1).
Its results are from computer tests. Its sensor, firmware and thresholds are specific
to that project. No LOOPØ code or firmware was used. The two useful questions for
noopU were whether a complete count can still give misleading HRV and whether a
status explanation is supported by the evidence. The
[transfer warning test](dated-readiness-2026-12-27.md#a-saved-time-can-hide-an-active-problem)
covers the second question. Keep a single empty transfer distinct from a current
fault, an active transfer and a prior completion.

[Lipponen and Tarvainen](https://pubmed.ncbi.nlm.nih.gov/31314618/) studied misaligned
beats separately from missed or extra beats. [Bellenger et al.](https://pmc.ncbi.nlm.nih.gov/articles/PMC8160717/)
found that editing and selection of the sleep period mattered on WHOOP 2.0. The
present study tests sensitivity in the [noopU code used for this release](https://github.com/UtkuDenizAltiok/noopU/commit/9d2c91a234275b7e773a4f35382563eacde8d9e8).
It cannot tell how often a WHOOP 5.0 produces an error, establish a clinical cutoff
or select a replacement filter.

## A check with an exact answer

Take 75 intervals of 800 ms. Move one interior beat 120 ms late. Two intervals
become 920 and 680 ms. Their sum is still 1,600 ms. The only nonzero changes between
intervals are 120, −240 and 120 ms. These intervals pass the existing local filter.

| Length | Intervals | Original RMSSD | RMSSD after one shift |
| --- | ---: | ---: | ---: |
| One minute | 75 | 0 ms | 34.17 ms |
| Five minutes | 375 | 0 ms | 15.20 ms |

The exact answer with `n` intervals is `sqrt(6 × 120² / (n − 1))`. An independent
endpoint calculation in [Python](../tools/measurement-review/intervals.py) and the
[Swift control](../tools/measurement-review/beat-shift.swift) agree. This deliberately
steady sequence isolates arithmetic. Actual intervals vary naturally.

## Paired replay of annotated beats

Use the same inclusion rules and sources as the [previous gap replay](overnight-evidence-2026-12-27.md#public-reference-and-design).
The three PhysioNet collections contributed 7,347 five-minute windows from
[NSR2DB](https://physionet.org/content/nsr2db/1.0.0/), 2,615 from
[NSRDB](https://physionet.org/content/nsrdb/1.0.0/) and 28 from
[MITDB](https://physionet.org/content/mitdb/1.0.0/). Only consecutive normal
annotations were eligible. Nine of the 48 MITDB recordings contributed any windows.
Do not draw conclusions about arrhythmias from this small, selected subset.
Credit the contributors of each collection, [Moody and Mark](https://doi.org/10.1109/51.932724)
for MITDB and [PhysioNet](https://doi.org/10.1038/s44360-026-00096-z).
The linked collections are distributed under [ODC-By 1.0](https://opendatacommons.org/licenses/by/1-0/).

Split the 9,990 complete windows into 49,950 minutes. Choose the beat nearest the
center of each minute. Advance or delay it by 40, 80, 120 or 200 ms. Adjust the two
affected intervals and the whole-second timestamp of the shifted beat. Confirm that
the intervals still sum to the original time and the order stays valid. Move one
beat at a time in both the minute and the enclosing five-minute window. In a separate
trial move one per minute throughout a five-minute window, alternating directions.

The [spot calculation](https://github.com/UtkuDenizAltiok/noopU/blob/9d2c91a234275b7e773a4f35382563eacde8d9e8/Packages/StrandAnalytics/Sources/StrandAnalytics/SpotHrvReading.swift)
keeps its normal rejection limit. The five-minute comparison uses the
[sleep calculation](https://github.com/UtkuDenizAltiok/noopU/blob/9d2c91a234275b7e773a4f35382563eacde8d9e8/Packages/StrandAnalytics/Sources/StrandAnalytics/SleepStager.swift)
including its coverage check. Compare each result with the **same function** applied
to the intact window. A pair needs both readings. The table counts a large rise only
when the result **more than doubles and increases by at least 10 ms**. The second
condition avoids overstating small changes near zero. This is a descriptive check.

| Duration | Beats moved | Shift per beat | Paired readings | Unable to compare | Large rises | Of these, every interval passed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 min | 1 | 40 ms | 99,835 | 65 | 0 | 0 |
| 1 min | 1 | 80 ms | 99,829 | 71 | 8,573 | 8,569 |
| 1 min | 1 | 120 ms | 99,823 | 77 | 29,540 | 29,481 |
| 1 min | 1 | 200 ms | 99,817 | 83 | 3,140 | 2,753 |
| 5 min | 1 | 40 ms | 99,900 | 0 | 0 | 0 |
| 5 min | 1 | 80 ms | 99,900 | 0 | 0 | 0 |
| 5 min | 1 | 120 ms | 99,900 | 0 | 0 | 0 |
| 5 min | 1 | 200 ms | 99,900 | 0 | 105 | 105 |
| 5 min | 5 | 40 ms | 19,980 | 0 | 0 | 0 |
| 5 min | 5 | 80 ms | 19,980 | 0 | 1,073 | 1,069 |
| 5 min | 5 | 120 ms | 19,980 | 0 | 5,073 | 4,153 |
| 5 min | 5 | 200 ms | 19,980 | 0 | 527 | 53 |

The existing range and local median filters can reject very large changes while
keeping smaller ones. Fewer rises at 200 ms cannot establish that a larger error is
safer. At 120 ms the large-rise count in short readings splits into 26,453, 3,031
and 56 by dataset in the order above. The corresponding five-minute, one-shift
trial had 17 doublings below the 10 ms condition. Pooled counts give more weight
to long recordings. Repeated perturbations are paired trials of the same signals.

### A possible shortcut failed

One moved beat directly affects up to three consecutive differences. As a check,
ask whether a run of at most three consecutive differences accounts for more than
half the total squared differences. Reset the run at each dropped interval.
This flagged 29,538 of the 29,540 large one-minute rises at 120 ms. It also flagged
660 of the 49,919 usable untouched minutes. With five shifts it flagged **one**
of 5,073 large five-minute rises. It cannot safely identify or correct a bad beat.

## Whole sessions from a chest strap

This check contains aggregate results from [Rossi et al., MMASH 1.0.0](https://doi.org/10.13026/cerq-fc86),
made available under the [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
The [source description](https://physionet.org/content/mmash/1.0.0/) identifies the
Polar H7 beat intervals and sleep periods recorded by actigraphy. These intervals
are an additional test input. They are neither expert ECG annotations nor a
simultaneous comparison with a WHOOP wrist signal.

Use the longest valid onset-to-out-of-bed interval per file. One of 22 sleep files
had no periods. Four listed an end before onset and were excluded without changing
dates. One of the remaining files offered two valid periods. Of the 17 selected
sessions, 15 produced an unmodified baseline, with 975 usable windows including any
final partial windows. Keep the same recorded sleep bounds, delivery seconds and
total interval time. Move a shared interval endpoint by 120 ms. Test both initial
directions. Alternate directions for repeated changes. Pick the nearest eligible
pair within five seconds of the center of each complete time bin. A gap can make an
edit impossible. Count it as unplaced and never substitute a zero change.

| Placement | Paired session comparisons | Edits placed / planned | Mean absolute change | Median | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: |
| Once near the middle | 26 | 26 / 30 | 0.038 ms | 0.015 ms | 0.105 ms |
| Once per five minutes | 30 | 1,852 / 2,136 | 2.96 ms | 2.61 ms | 5.98 ms |
| Once per minute | 30 | 9,356 / 10,740 | 13.20 ms | 13.34 ms | 22.65 ms |

Two sessions had no eligible pair near the midpoint, so each lost both single-edit
comparisons. No edited session lost its score. The repeated changes are deliberate
stress conditions. This experiment does not estimate the actual error rate or
accuracy of the original chest or wrist recordings.

## Repeat the checks

From the app checkout, use the [ECG annotations](../tools/ecg-annotations/fetch.py)
and place the original [MMASH ZIP and license](https://physionet.org/content/mmash/1.0.0/#files-panel)
under `../datasets/mmash-1.0.0/`. Keep these data outside both branches.
The [reader](../tools/measurement-review/mmash.py) checks the published ZIP digest,
reads only the interval and sleep entries, and streams to an
[in-memory session calculation](../tools/measurement-review/mmash.swift).

```bash
python3.12 -I dist/tools/ecg-annotations/fetch.py ../datasets nsr2db nsrdb mitdb
bash dist/tools/night-lab/run.sh --demo --count 6
python3.12 -I dist/tools/measurement-review/intervals.py
```

The complete three-collection table contains 42 groups. The reference aggregate
TSV on this Mac has SHA-256
`e6d382db3661894bcb75054fb14c449f88833997fbac6f9611707a82c7ca1f3f`.
These checks used optimized Swift with Python controls. The additional experiments
did not run on Android. No new cleaner, score adjustment or rejection rule shipped.
