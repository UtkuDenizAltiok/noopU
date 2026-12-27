# What can an earlier day tell you?

The [first reproduction](overnight-evidence-2026-12-27.md#reproduction-before-the-readiness-change)
selected January 28 and then added seven later days. The app changed its reading of January 28.
The separate long-term load chart already ended on the intended date. Both analyses need to
respect the selected date.

## Repeatable checks

Run from the app checkout with synthetic data.

```sh
swift test --package-path Packages/StrandAnalytics --filter ReadinessTrainingLoadTests
bash dist/tools/night-lab/run.sh --demo --count 6
bash dist/tools/readiness-days/run.sh --require-corrected
bash dist/tools/readiness-days/oracle.sh
python3.12 -I dist/tools/readiness-days/compare-days.py
```

| Synthetic case | Before | After |
| --- | --- | --- |
| 28 consecutive days at the same load | Balanced, 1.000 | Balanced, 1.000 |
| Same date, seven heavier days appended | Strained, 2.286 | Balanced, 1.000 |
| 21 days in January, seven in March | Balanced, 1.000 | Insufficient, no comparison |
| No overnight heart readings on the selected day | Balanced, 1.000 | Insufficient, descriptive ratio 1.000 |
| January 26 absent from the last week | Balanced, 1.000 | Balanced on overnight readings, no load comparison |

The numbers refer to the seven-day average divided by the longer average. A continuous
14–27 days still supports the original partial comparison. The label gives the actual count.
A missing strain value, absent day or disputed load breaks the run. A recorded zero stays.
The compact window retains a single observation for matching duplicates. A conflict in one
field leaves other matching fields usable. The separate long-term chart still rejects duplicate
inputs. Neither model modifies stored history.

Overnight comparisons use at most the preceding 30 calendar dates. Each signal needs its own
seven baseline readings and at least one within the existing 14-day freshness limit. There is
no substitute from a later night. The current row needs a supported overnight comparison
before any training verdict appears. A respiratory increase can flag a change under the existing
rules. A normal breathing estimate by itself supplies no verdict. The existing scale, weights,
overnight measurements and thresholds are unchanged.

The tests failed against the old [Apple and Android source](https://github.com/UtkuDenizAltiok/noop/commit/ea62d2ca1).
All four targeted Android cases failed as expected in [the negative test](https://github.com/UtkuDenizAltiok/noop/actions/runs/52154909020).
Twelve unrelated tests also encountered a dependency download error. The fixture digest covers
4,096 generated histories including leap day, month boundaries, changing overnight values, gaps,
zeros, duplicates, row order and future entries. It includes the readiness level, confidence,
ordered flags, actual comparison length and exact floating-point bits of both load measures.
The optimized Swift reference produced `ff39515337f96d60`. The two test suites pin this value. Raising the minimum from 14 to 28 deliberately broke both
the length test and the oracle. Restored the source, checked its checksum and ran all ten tests
successfully. [Android CI](https://github.com/UtkuDenizAltiok/noop/actions/runs/52156309781)
matched the reference and the earlier dependency errors cleared. The run counted 6,825 tests
with six skips and no failures.

### Independent calendar check

Matching implementations could share an error. A second test generates keys with Python's
calendar and computes expected means and sample standard deviations directly from known
daily values. It exercises five dates including the leap year 2000, the non-leap century
2100, a year boundary and both seasonal clock changes. Each combines eight load patterns,
32 break positions and six forms of missing, repeated or altered data. All 7,680 histories
matched Swift for the reported comparison length, the ratio and monotony, with a tolerance
of 1e-12 for floating-point arithmetic. A control copy that omitted the explicit date failed.
This compares calendar keys. It does not test how a device assigns local dates while travelling.

## Explaining the suggestion

A high ratio describes a heavier week. The [methodological review](https://pubmed.ncbi.nlm.nih.gov/32502973/)
questions using this ratio for injury prevention. The [team-sport meta-analysis](https://pubmed.ncbi.nlm.nih.gov/42662491/)
reports associations in groups of athletes. Neither validates an injury prediction for an individual
using NOOP. The app describes what changed and retains the existing level boundaries for comparable
histories. These tests establish date selection and arithmetic. They cannot establish the right
workout for a particular wearer.

Simple Today uses the comparisons behind the current reading. It prioritizes unfavorable readings,
gives up to two reasons for a recovery day and keeps a low Charge from prompting a hard workout.
A dated earlier Charge stays visible. A pending transfer, a dashboard refresh or a past selection
cannot use it for a new Effort range. A morning answer remains an optional personal observation.
The information button on Your day opens the evidence and the guide in one tap.

## LOOPØ review

Reviewed [revision 6735e75](https://github.com/Het-Bhavsar/loop0/tree/6735e75e99d6ffefc7ab9b74529675c93b73ce2e)
as a public source reference. This was a review of the design, documents and code. No third-party
code ran or entered NOOP. The project describes its own band and data format. Its
[testing report](https://github.com/Het-Bhavsar/loop0/blob/6735e75e99d6ffefc7ab9b74529675c93b73ce2e/docs/testing.md)
identifies simulations and a sensor evaluation board. No assembled LOOPØ is reported there.

| Source | What the implementation does | Check for NOOP |
| --- | --- | --- |
| [Ready](https://github.com/Het-Bhavsar/loop0/blob/6735e75e99d6ffefc7ab9b74529675c93b73ce2e/app/phone/lib/screens/ready.dart) and [history](https://github.com/Het-Bhavsar/loop0/blob/6735e75e99d6ffefc7ab9b74529675c93b73ce2e/app/phone/lib/model/history.dart) | Resolves the chosen date, its preceding calendar dates and a comparison with the wearer's own nights. The weekly display can leave a day blank. | Verify the date of every input, include the real comparison length and put the actual readings behind Your day. |
| [Phone transfers](https://github.com/Het-Bhavsar/loop0/blob/6735e75e99d6ffefc7ab9b74529675c93b73ce2e/app/phone/lib/model/app_model.dart) and [Today](https://github.com/Het-Bhavsar/loop0/blob/6735e75e99d6ffefc7ab9b74529675c93b73ce2e/app/phone/lib/screens/today.dart) | Separates the saved position from missing or undated records. The phone can show an explicit warning even after an earlier sync. | Replay a stored timestamp with a fresh warning. A completion cannot prove every expected record is present. |
| [Scoring](https://github.com/Het-Bhavsar/loop0/blob/6735e75e99d6ffefc7ab9b74529675c93b73ce2e/sdk/dart/lib/src/scores.dart) | Uses minute summaries and personal reference values. The model has its own inputs and weights. | Keep NOOP's validated input selection. Do not transplant weights, assume access to the same sensors or treat another band's minute totals as calibration. |
| [Stage evaluation](https://github.com/Het-Bhavsar/loop0/blob/6735e75e99d6ffefc7ab9b74529675c93b73ce2e/docs/sleep-and-rhythm.md) | Separates stage agreement from performance across the simulated pipeline and reports a simple comparison baseline. | Compare the same labelled intervals and missing-motion exclusions. Their selected nights, minute bins and evaluation windows differ from [NOOP's two-cohort analysis](whoop5-2026-12-14/feedback.md), so a ranking would be misleading. |

### A saved time can hide an active problem

In the regression test an earlier completion was five seconds old. The original Apple status
still reported success for each of four inputs: repeated offloads without history, the separate
sustained-empty indicator, pending records and a reported error. The corrected resolver gives
an active transfer first place, then the empty-history and error indicators, then pending
history, then the stored time. Clearing the indicators restores the time. The test suite
`SyncChipStateTests` and its Android twin exercise these transitions. An isolated empty
transfer without those flags does not trigger a new warning. NOOP does not infer an exact
missing count or a firmware limitation. The display change sends no radio commands.

## Simulator findings

In the first 448 walkthrough, a stable pattern of daily effort was the only caution. The
overnight signals were neutral or favorable. The new presentation nevertheless hid the
moderate range and suggested starting easy based only on training variety. The same
thing happened with a lighter week. Both examples failed a focused test. Keep these
descriptive comparisons in the guide and use the overnight signal for the regular
suggestion. A higher load or an adverse overnight comparison still has priority.

The two screens also used different normal values for the same resting pulse. The existing
Charge baseline includes a 21-day window. Readiness uses up to 30 preceding days. The
guide now names both periods. The weekly report describes the Charge-based comparison it
actually computes, without promising a suggestion every morning.

On [the revised source](https://github.com/UtkuDenizAltiok/noop/commit/8b1007ba8) the focused
tests passed. Full verification returned 651 storage, 2,209 analytics, 327 import and 2,574 Mac
tests with three skips across these suites and no failures. The 127 governance tests, translations,
source checks, simulator and iPhone Release build passed. The local iPhone package included
the widget and the new explanation in nine translations. [Android verification](https://github.com/UtkuDenizAltiok/noop/actions/runs/52160757970)
returned 6,825 tests, six skipped and no failures. Android verification here covers compilation
and JVM tests. No Android device or emulator was used.

Checked six screens on both a small dark-mode iPhone SE simulator and a light-mode iPhone 17e
simulator. The same fixture now shows a regular training day, the lower resting pulse as its
reason and the moderate range. The guide displays the heart readings, seven-day versus
28-day comparison, explanation of similar effort and the two baseline periods. The smaller
screen needs scrolling to see the progress sentence below the bar. Today and Sleep agreed.
The welcome, weekly summary and optional morning check-in remained readable. The demo devices
were removed. No live strap, battery discharge or background radio test was performed.
