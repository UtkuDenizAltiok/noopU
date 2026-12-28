# State

Updated **28 Dec 2026**. Current facts and unfinished work only; finished work is in [History](HISTORY.md).

## Now

[**noopU 13.0.0**](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest)
is live. The [shared build](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52214351197)
published iPhone **449** with its widget, universal Mac **205**, both Android
**564** packages and the unchanged Lift Log template. No release work is pending.
Use the [in-place update](https://github.com/UtkuDenizAltiok/noopU/blob/main/docs/INSTALL.md#iphone)
for this project's NOOP 13. Keep the existing app, account, extension and data.

- The [executable source](https://github.com/UtkuDenizAltiok/noopU/commit/9d2c91a234275b7e773a4f35382563eacde8d9e8)
  is `9d2c91a23`. Main, the rolling tag and the release target agree at
  [`67f54976e`](https://github.com/UtkuDenizAltiok/noopU/commit/67f54976ee0d9dfe33bb30ee66f6f77a4fab679b).
  Only the feed, reader guides, update preview and publication tools followed the build.
  All checks passed. The [download record](audits/measurement-review-2026-12-28.md#published-files)
  includes both sets of links and the five file hashes.
- [noopU](https://github.com/UtkuDenizAltiok/noopU) is the renamed repository.
  The previous links still work. Both worktrees use the new address. The About panel,
  topics, screenshots and social image are live. Public Issues and Discussions remain
  closed. Private vulnerability reporting is enabled.
- The [measurement review](audits/measurement-review-2026-12-28.md) covers late
  movement and heart history, dates, score attribution, workout updates, charts,
  privacy and a simulated 448-to-449 upgrade. The [beat timing follow-up](audits/beat-timing-2026-12-28.md)
  covers LOOPØ 0.12.1, public ECG annotations and MMASH. Keep the HRV filter and
  radio timing. There was no physical phone, strap or battery-life test.
- The GitHub packages are the release. Local development IPAs can embed personal
  build paths. Use the [isolated workflow](WORKFLOW.md#4-public-builds-for-android-macos-and-iphone)
  for any fallback. The local comparison that failed this check stayed private.
  Generated build products were cleared. Rebuild before the next simulator walk.

**Product priority, reaffirmed 14 Dec.** [Simple mode](features/simple-mode.md) should answer the
wearer's question in plain words first. Today gives one clear suggestion for the day, explains why and
says when data is still arriving. Put supporting numbers and technical detail one tap away. Keep the
full view and Lift Log available. Apply this to every change, including the feedback questions.

**The planned developer export was reviewed locally on 14 Dec.** Keep the report in the private lab directory. No reminder, repeat request or new deadline. [Build 441](features/lab.md) separates estimates from sleep edits, accepts uncertainty, captures available scores, limits nap questions and recovers saved profile inputs. See [the second sleep cohort and synthetic edit probe](audits/whoop5-2026-12-14/feedback.md).

**Delivery and timing, 15 Dec.** Work only when the owner messages. Own the investigation and priorities in
each requested session. No scheduled work, reminders or deadline for a new file. The owner may offer another
developer ZIP after a few nights. Keep personal files and their findings private. Use the
[public release procedure](WORKFLOW.md#4-public-builds-for-android-macos-and-iphone) for everyone.

Install over the existing iPhone app in AltStore with the same Apple ID. Keep the widget.
Open noopU once after installing. From NOOP 13 use the direct download for the first
update. Older versions can miss the new name. Windows runs developer tests only.

See [the earlier review](audits/overnight-evidence-2026-12-27.md) for overnight readings,
workout timing, startup, widgets and the original readiness reproduction.

The [sync review](audits/sync-and-battery-2026-12-25.md) reviews connection and history handling
alongside seven other projects. The app now uses the newest valid battery readings, refreshes Stress on
late movement or beats, and keeps dashboard readings with the active band. On Apple devices, a burst
of transfers shares a refresh. A saved timestamp no longer starts a new scoring job. A check-in
keeps the offered night and drops mixed scores when a refresh intervenes. Keep the 30-minute
background spacing. Hardware reconnection, background delivery and energy use remain unmeasured.

The [preceding review](audits/measurement-continuity-2026-12-25.md) covers corrected sleep and heart
readings, the step day, changing straps and high heart rate alerts. An explicit sleep edit now
recomputes the affected heart readings before Charge and later baselines when the underlying samples
are available. A morning estimate stays separate. Calibration on iPhone is now per stored source.
Preserve an ambiguous old setting. Never bulk-rescale older days without evidence for each source and
the original divisor. The warning history resets on a change of active source.

The [review of seven projects](audits/seven-projects-2026-12-25.md) covers the iPhone step comparison
and widgets. The phone needs a full interval before a walk can influence calibration. Daily steps are
still strap-only. Open the app once after updating. Widget pulses expire by receipt time, daily
scores use the selected date, and pairing alone cannot light the connection indicator.

The [permission review](audits/permissions-2026-12-25.md) covers setup, alarms and paused GPS workouts.
Mac tests run separately from the normal app. Use the [verification procedure](WORKFLOW.md#2-verification)
and [preview compiler output](WORKFLOW.md#8-caches) before cleanup. Build outputs were cleared after
checking the release. Run verification to regenerate the app before a new simulator walk.

The [morning review](audits/morning-evidence-2026-12-25.md) covers the simulator, public sleep data,
step history and sources. Prioritize improvements to existing features. There was no hardware or firmware
test. A live pulse alone cannot tell whether saved history syncs. Avoid drawing a firmware conclusion from
a single empty transfer.

- The owner confirmed GitHub-only Android checks. Keep the two APKs
  together and use no Android emulator. See [Workflow](WORKFLOW.md#2-verification).
- **What 13.0.0 holds beyond 12.0.0:** Simple mode v6 (steps 1–7), the high heart rate warning, the developer loop
  (morning check-in, developer export), the sleep onset and the wake rescoring (PSG-measured), "fell asleep / woke",
  the nap questions, one sleep need (own or automatic by age), the Sleep Regularity Index in Rest, the week's WHO
  minutes from heart rate, the iPhone step calibration, F17, F12, and every fix listed in History since September.

### Open work, in order

1. **Sync, steps and sleep feedback**
   - [Build 448](audits/dated-readiness-2026-12-27.md) gives current transfer problems priority
     over a saved completion time. Test only with volunteered evidence for actual radio behavior.
   - [Build 446](audits/sync-and-battery-2026-12-25.md) separates a saved transfer time from a new
     completion. Today, Sleep and optional check-ins now include the dashboard refresh after transfer.
     The [synthetic restart](audits/overnight-evidence-2026-12-27.md#what-the-screen-can-say-after-a-disconnect)
     covers the midnight widget gap and later arrival. When new hardware evidence is offered,
     compare a live pulse with actual history after an empty or interrupted transfer. Retain the current
     radio timings until there is comparable on-band evidence. Check actual battery discharge and phone
     energy separately. The synthetic timing covers a single database read.
   - The older-day issue is now [reproduced](features/steps.md). A blind rescale can corrupt partial days.
     Check strap changes and original factor provenance before any write. Preserve incomplete and imported
     days. Keep daily steps strap-only. Leave walking thresholds unchanged.
   - [Cycle boundaries](audits/measurement-continuity-2026-12-25.md) still differ from Sleep on
     wholly daytime blocks with no learned schedule. A [split night replay](audits/measurement-review-2026-12-28.md#a-split-night-after-a-clock-change)
     shows that a change of UTC offset can alter a stored step-day boundary. Keep explicit naps
     separate. Compare original-zone evidence with offset changes in one zone, travel and edits
     before changing the timing rules or writing historical data.
2. **Remaining display coverage.** The [December review](BACKLOG.md#december-review-of-the-numbered-findings)
   covers F1, F2, F3, F5, F6, F11, F13, F16, F21 and F23–F26. Check any remaining
   isolated formatters against the tested helpers at the boundary where a raw value
   enters the screen. Keep file and diagnostic representations stable.
3. **F18 needs hardware evidence.** Check arrival times, a steady heart rate, one
   gap and the actual buzzes together before changing coaching timing. Synthetic
   cues establish what should happen for those arrivals only.
4. **The Android twin of Simple mode** and `noop.simpleMode` in the `.noopbak` whitelist on both platforms
   (Simple mode is iOS-only today). Large; plan it in steps like v6.
5. **Historical handbook retention is a separate owner decision.** Earlier commits
   predate the current privacy rules. The earlier clean-history proposal has not been
   applied. Keep local archival copies private. A repository rename does not rewrite
   old commits. Never publish the local backup or use an old snapshot over this tree.
6. **Needs evidence first:** S13 (a nocturnal norm for resting heart rate and RMSSD by age, Backlog); W2 (the
   heart rate warning's on/off at the limit, only if it annoys in real use); Vitality's regularity input.

## Where everything is

- **Repository:** [UtkuDenizAltiok/noopU](https://github.com/UtkuDenizAltiok/noopU). `main` = the product (13.0.0);
  `handbook` = this handbook. History branches (kept): the 17 branches of the old pull requests to the original
  repository, `feat/simple-mode`, `feat/developer-loop`, `feat/high-hr-warning`, `feat/v6-step7-and-feedback`,
  `testing-stack`, `testing-build` and the tag `fork/ships-template` (the pipeline before 27 Nov). The original
  repository is absent from the remotes. GitHub still shows the original fork
  relationship. Keep the original credits and historical records.
- **Owner download** at [testing-latest](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest).
  Keep `com.noopapp.noop` and its widget identity. The phone display name is noopU
  starting at 449. Keep the five stable download filenames.
- **Calibration update** builds on the November draft `e2552574`. The local branch `codex/step-calibration` is merged into `main` at the same commit.
- **On the owner's Mac:** `~/Developer/noop/` holds `app/` (main), `handbook/` (this branch; linked as
  `app/dist`), `noop-private-utku/` (his private files, never published; its `README.md` lists them; reached as
  `handbook/private`), `datasets/` (Sleep-Accel, BIDMC, selected AAUWSS 1.1 files, BIDSleep 1.0.1 labels, MMASH and public PhysioNet ECG annotations). Build products and logs: `~/Library/Caches/noop-handbook/`.
  The simulator is "iPhone 18 Pro". Toolchain: Xcode 27.2, XcodeGen, gh, Python 3.12.

## Next safe action

From `app/` run `bash dist/tools/checkpoint.sh status --net`. Start with any
new report from the owner. Without one, run
`bash dist/tools/measurement-review/run.sh` and extend the
[split-night replay](audits/measurement-review-2026-12-28.md#a-split-night-after-a-clock-change)
to compare clock changes in a single named time zone with travel and a corrected
sleep onset. Test an explicit nap and a change of wake date. Keep historical writes
off until both platforms can identify the original interval without guessing.
Use public or synthetic records. No follow-up or data request is scheduled.
