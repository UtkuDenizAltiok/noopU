# Which checks ran on noopU 13

29 December 2026 · iPhone 452–453 · Mac 209–210 · Android 566

## Where the eight skips came from

The [earlier Android job](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133445)
reported six skips as a single number. The Mac app added two. The
[diagnostic job](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52494807160)
listed the exact Android names from the test results before any of those inputs changed.
The following table accounts for those eight cases.

| Test | Previous reason | Coverage now |
|---|---|---|
| Android HrvGoldAgreementTest | No external reference windows at a fixed development path | Independent NumPy statistics for 14 deterministic series |
| Android HrvFreqAgreementTest | Missing SciPy reference file | All 14 LF/HF comparisons must be present and within 1% on generated windows |
| Android HrvOpticalRobustnessTest | Missing regular reference windows | Gap-aware and naive errors compared on 12 regular series with 5%, 10% and 20% spikes |
| Android RecoveryAgreementTest | Missing formula reference | 50 cases including absent and unusable baselines |
| Android RealDataRundownTest | No paired backup intervals and original WHOOP labels | Remains opt-in via `NOOP_RR_FIXTURE` |
| Android Whoop5RawOpticalTest, full corpus | No original deep-buffer archive | Remains opt-in via `WHOOP_R20_CORPUS`. Ordinary reference vectors and malformed frame checks run separately |
| Mac XiaomiImporterIntegrationTests, real export | No full Mi Fitness database | Original opt-in test retained. A new 120-day generated database runs twice through the app and store |
| Mac RawHistoryArchiveReplayTests, protection | iOS file protection is unavailable on macOS | The upgrade test also probes the production writer in a disposable iPhone simulator |

There are two further opt-in tests in the Swift package job. StrandImport's
real-export check needs the same `XIAOMI_REAL_DB` as the Mac app. Its parser
also gets the 120-day generated input. WhoopProtocol's full-corpus test uses
`WHOOP_R20_CORPUS` too. The historical 29,203-frame result refers to the
original recording. The tests also accept a compatible capture of another size.
These checks cannot be validated by renaming synthetic data.

[The additional replay](../tools/measurement-review/optical-replay.py) runs
the Swift corpus test on the two original published records with independent
envelope timestamps. Both decoded with zero mismatches. This exercises the
file path on real public vectors and leaves the full-capture question open.

The [first Android comparison run](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52497653627)
reported 6,875 tests, two skipped, no failures or errors. Android checks for
the four required test classes on every run. [Swift consumes the same
control file](https://github.com/UtkuDenizAltiok/noopU/blob/main/Packages/StrandAnalytics/Tests/StrandAnalyticsTests/AgreementControlsTests.swift).
External recordings remain separate. The controls verify the calculations
and regression boundaries. They cannot establish accuracy on a wrist.

The [fresh corrected Android build](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52498687084)
compiled both Kotlin tasks with zero warnings. All 6,873 runnable checks passed.
The Swift storage and analytics suites ran 651 and 2,228 tests. Imports ran
327 plus one opt-in skip. The Mac host ran 2,626 plus the two expected skips.
The iOS simulator build, isolated iPhone release build, translation checks,
127 parity governance tests and cross-platform checks passed. These Apple
logs contain no compiler or linker warnings.

## How to repeat the checks

Follow the [verification procedure](../WORKFLOW.md#2-verification) and run
[the diagnostic reader](../WORKFLOW.md#reading-compiler-and-skip-reports).
Save complete logs. Compare a fresh build of each product, since cached
Kotlin tasks and incremental Swift builds may print no warnings even when
recompilation would produce them.

- The earlier isolated Apple device build warned at 100 distinct source
  locations. The earlier [uncached Kotlin run](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52387240550)
  reported ten production and six test locations. Repeated diagnostics across
  architectures are counted once per source line and column within a log.
- The Swift changes cover immutable values shared across isolation boundaries,
  actor lifetimes, Combine imports, localized labels, availability checks and
  throwing ZIP initializers. The Mac app still targets macOS 13. The test bundle
  targets 14 to match Xcode 27's XCTest libraries. Device identifiers, app
  identifiers, database schema, scoring rules and Bluetooth timing are unchanged.
- All manifests and lockfiles use exact [GRDB 7.12.1](https://github.com/groue/GRDB.swift/releases/tag/v7.12.1)
  and [ZIPFoundation 0.9.21](https://github.com/weichsel/ZIPFoundation/releases/tag/0.9.21)
  releases. The helper programs now find GRDB's renamed SQLite module.
- Android uses current vibration and mirrored icon APIs. Redundant checks and
  unused state were removed. A branch check was stopped to restore a dashboard
  gauge helper before testing the corrected revision. No release used that edit.

## Private feedback

The [AI review](../features/ai-review.md) uses the full private evidence.
A two-strap test now checks three overlapping days, partial history, recorded
zeros, missing displayed readings and per-source rows. A conflicting
stored value stays out of the combined storage table. Stored rows cannot
fill a gap on the screen. A second test catches a case where matching diary
totals allowed conclusions from a transfer still in progress. Both reports
must be stable for fresh comparisons and revisions to be shown.

A further two checks cover an offset change and a displayed day that rolls
over before the morning cutoff. Each initially produced a comparison across
a changing context. The corrected reader withholds that comparison, keeps
the original answers and indexes sensor seconds by UTC source and date.

In a simulated update from iPhone 451 to 452, 1,360 generated records in
six tables matched before installation, after installation and after reopening.
An export from a disposable copy of the app then passed the independent review.
It contained 37 database tables, 120 nights, 87 workouts, 186 journal rows and
no actual strap samples. The file protection probe wrote the archive. The
simulator returned neither protection attribute. A physical iPhone is needed
to establish the protection class and behavior when locked.

The device extension keeps phone and strap power separate. Generated cases
cover unavailable phone levels, the real zero boundary, overlap between app
performance windows, mixed builds and unexpected free text. Summary rows
never sum hang or crash observations across those reports.

The month-scale run checked 31 generated nights with 892,800 heart readings
and 892,800 intervals. It checked counts, coverage, gaps, adjacent intervals
and the diagnostic result. The AI reader also checks each stream total and
indexes occupancy and timestamp gaps per UTC date and source. The complete
pass took about five seconds on the development Mac in one trial. It cannot
establish phone battery life.

## Published verification

[Build 452](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52501288207) completed in 51 minutes on the
first attempt. The [Swift package job](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52501210262)
covered all eleven projects. The [Android run](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52501210340)
confirmed the two remaining opt-in skips. The complete release log, package
job, uncached Android compile, clean universal Mac and device builds had
zero source compiler or linker warnings. Verified the old downloads before
publication, then checked every new file against the hosted artifacts.
The size correction touched only the two AltStore byte counts.

## Device evidence release

[The release](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52510447236) took 36.6 minutes on attempt one.
The iPhone job's generator setup fell from 11 minutes 12 seconds to four
seconds with the [verified upstream binary](https://github.com/yonaskolb/XcodeGen/releases/tag/2.49.1).
The Mac and Intel iPhone jobs used the same version. A mismatched digest
failed the preparation test before extraction. Runner availability and
compiler times vary independently.

- The isolated phone, universal Mac, simulator, Mac test suite and GitHub
  release logs contained zero compiler or linker warnings. The Mac suite
  completed 2,629 runnable tests with two documented skips. The [Android
  tests](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52510406450) passed 6,873
  with the two expected skips. See the earlier fresh Kotlin build for
  compiler evidence. Android app code did not change for this release.
- All 55 handbook tests passed, including 17 full-report cases. The new
  reader also opened the previous version's simulator report.
  The [Apple diagnostics](../features/ai-review.md#investigate-phone-performance)
  depend on the OS. See [Apple’s retained metric reports](https://developer.apple.com/documentation/metrickit/mxmetricmanager/pastpayloads)
  and [battery monitoring](https://developer.apple.com/documentation/uikit/uidevice/isbatterymonitoringenabled).
- The second simulated upgrade, from 452 to 453, preserved the same 1,360
  generated records. The seven-file archive matched its checksums. The
  reader recovered 37 database tables, 120 sleep sessions, 87 workouts,
  186 journal rows and the device evidence. The simulator supplied no
  battery level, historical iOS performance windows or file protection
  attributes. No claim about actual drain, locked-device behavior,
  physical Bluetooth reliability or measurement accuracy follows from this.
- Inspected eleven common screens on a standard simulated phone including
  the morning offer. On the smaller screen checked English light and dark
  and German dark appearances for the export and notice. The exact notice
  matched ten languages in the hosted iPhone package. The guide and device
  evidence fields are present in both Apple packages.
- Verified all five downloads against the hosted artifacts, the iPhone
  signing and widget checks, update feed, release target, gallery and both
  repository names. The [build source](https://github.com/UtkuDenizAltiok/noopU/commit/d51ea0c0a74ad3346bf4bbdddb80313d6366638e) and
  [final target](https://github.com/UtkuDenizAltiok/noopU/commit/48b86258599dfb2873c962322d75ebb234918db9) differ only in the
  two byte counts. The release APK, debug APK, IPA, universal ZIP and
  workbook are on [GitHub Releases](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest).
