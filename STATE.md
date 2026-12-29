# State

Updated **29 Dec 2026**. Current facts and unfinished work only; finished work is in [History](HISTORY.md).

## Now

The [website](https://utkudenizaltiok.github.io/noopU/), [public sample](https://utkudenizaltiok.github.io/noopU/report/)
and [audit](https://utkudenizaltiok.github.io/noopU/audit/) use only generated
records, project images and public engineering evidence.

[**noopU 13.0.0**](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest)
is live. [One shared run](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52486170218)
published iPhone **451** with its widget, universal Mac **208**, both Android
**565** packages and the Lift Log template. All five downloads match the
verified build outputs. Update over the existing installation.

- [Build source](https://github.com/UtkuDenizAltiok/noopU/commit/7db3fb7accf0099d21d5f49542963588db047ef7)
  is `7db3fb7ac`. The final main, release target and `testing-latest` are
  [`5598bac01`](https://github.com/UtkuDenizAltiok/noopU/commit/5598bac01e7983ff60b4217727c982ceeed67ec1).
  Only the two AltStore size fields and the public example links in the reading
  guide changed after compilation. The IPA is 25,841,232 bytes. Both repository
  names, nine pages, nine images, the feed, widget, translations and signatures
  passed the release checks.
- On iPhone or Mac, **Create full report** builds a private ZIP. Explain that
  it includes the entire backup and is unencrypted. For confirmed handoffs
  use the [full private review](features/lab.md#full-private-review-on-the-mac).
  Do not exchange personal data on GitHub. On request, the small summary is
  still available. Never auto-upload, retune or combine overlapping reports.
- [The investigation](audits/full-review-2026-12-29.md) covers the historical
  delays, successful reruns, backup integrity, review workflow and button contrast.
  All [eleven Swift projects](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133486)
  passed in one job. The [Android run](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52485133445)
  passed. No retries were needed for this release. The simulated upgrades retained
  1,360 rows in six tables. The Mac morning checks and generated archive transfer
  passed. No physical strap, battery, real-phone or personal signing test.
- The public website is the repository homepage. [Pages](https://github.com/UtkuDenizAltiok/noopU/actions/runs/52489935442)
  published the standalone [site branch](https://github.com/UtkuDenizAltiok/noopU/tree/gh-pages)
  from `fb87651d9`. Use the [generation and publication procedure](tools/public-site/README.md).
  All nine web resources were compared with the generated files over public HTTPS.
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
  for any fallback. No local package was published. Generated build products
  were cleared. Rebuild before the next simulator walk.

**Product priority, reaffirmed 14 Dec.** [Simple mode](features/simple-mode.md) should answer the
wearer's question in plain words first. Today gives one clear suggestion for the day, explains why and
says when data is still arriving. Put supporting numbers and technical detail one tap away. Keep the
full view and Lift Log available. Apply this to every change, including the feedback questions.

**The planned developer export was reviewed locally on 14 Dec.** Keep the report in the private lab directory. No reminder, repeat request or new deadline. [Build 441](features/lab.md) separates estimates from sleep edits, accepts uncertainty, captures available scores, limits nap questions and recovers saved profile inputs. See [the second sleep cohort and synthetic edit probe](audits/whoop5-2026-12-14/feedback.md).

**Delivery and timing, 15 Dec.** Work only when the owner messages. Own the investigation and priorities in
each requested session. No scheduled work, reminders or deadline for a new file.
Prefer the full private ZIP for a detailed review. A totals-only summary remains optional. Keep personal files and their findings private. Use the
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
     separate. The [named clock and travel checks](audits/personal-review-2026-12-28.md#a-split-night-across-a-clock-change)
     show a wake date can move even if eligibility is unchanged. Retain the timing rules
     until both platforms can establish the original source and bounds.
2. **Remaining display coverage.** The shared filled Apple actions now pass the
   contrast checks. Audit independent controls such as the welcome screen’s
   “Got it” button and labels on nonstandard backgrounds separately. Some
   inherited compiler warnings remain around isolation and platform APIs.
   Keep macOS 13 support and verify behavior before changing event delivery.
   The [December review](BACKLOG.md#december-review-of-the-numbered-findings)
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

From `app/` run `bash dist/tools/checkpoint.sh status --net`. Verify the live site,
release and current head before taking new actions. For a confirmed handoff, follow
[the full review](features/lab.md#full-private-review-on-the-mac). Use the explicit
file or `python3.12 -I dist/tools/lab.py --latest --details`. Add `--previous`
only for a verified earlier review of the same wearer. Prioritize evidence about
actual first history, missing nights and reconnects. Keep personal results private.

Without a handoff, start with `python3.12 -I dist/tools/test_full_review.py` and
`python3.12 -I dist/tools/measurement-review/report-scale.py`. Extend the generated
checks to a first pairing followed by a second strap and partial history across
multiple days. Check displayed versus stored source attribution before making any
scoring change. No scheduled follow-up or additional file request.
