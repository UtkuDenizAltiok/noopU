# How morning check-ins guide improvements

## The loop

**Use the full private report for a requested in-depth review.** The wearer chooses
when and what to share. The app can collect answers locally. It never schedules
an upload. Leave the smaller summary available for anyone who prefers just totals.

1. **Check the first transfer.** On WHOOP 5.0, record whether a new interval appears in
   saved history after a sync. A live pulse alone cannot establish that sleep, motion
   or beat intervals reached the app. A new strap needs time to accumulate history.
2. **Ask before showing the scores.** On iPhone open **More → Help → Feedback and
   developer export** in Simple mode, or **More → Test Centre** in full view.
   On Mac 207 or later select **Test Centre** in the sidebar. Turn on
   **Morning check-in**. Answer the automatic prompt when convenient. An unsure
   answer, a skipped day or a delay is fine. If a sync changes the readings, **Not now**
   makes another attempt possible in an hour. A manual answer replaces the journal
   entry for that day and stays out of the comparison.
3. **Review locally.** The Test Centre shows how many mornings had both a rating
   and an available score, and how many could be tested. Seven usable earlier
   mornings within 28 calendar days allow the first comparison on the next
   usable day. Each score has its own history. There is no scheduled deadline.
4. **For a full review**, wait for the current sync to finish when practical, then
   tap **Create full report** at the top of that screen. Share the unencrypted
   ZIP directly to the Mac by AirDrop. Keep it private. The ZIP includes a backup,
   settings, journal, diagnostics and any available records. Never post it in a
   public issue. No additional backup or log is needed.
5. **If only totals are wanted**, the separate **Share check-in summary** action
   creates `noopU-check-in-summary.json`. It contains counts, method settings and
   error totals. Small counts may reveal an answer. After a confirmed transfer
   run `python3.12 -I dist/tools/review.py --latest`. Never add totals from
   overlapping reports.

### Full private review on the Mac

After the wearer confirms the transfer, verify the intended file by its name and
time. From `app/` use the explicit path or run the following command for the
newest developer ZIP in the private inbox or Downloads.

```sh
python3.12 -I dist/tools/lab.py --latest --details
```

The tool creates a fresh directory under `dist/private/lab/`. The reviewer
starts with `private-review/AI-REVIEW.md`. Use `evidence.json` to locate the
signal, time range, source and database columns. Compare `review.json` with
the original `lab.json`, logs and read-only database. The HTML view is an
optional convenience. Keep all outputs private. Never attach a personal
report to a public conversation. The report
uses 90 calendar days for the coverage table. `--days 365` widens that table.
All available resolved days, native morning entries, qualifying sleep sessions,
workouts and raw source counts remain available. Diary totals always use the
app's 90-day window with up to 28 earlier days for comparison.

1. Check file hashes, database consistency, log truncation and the independent
   diary comparison. A checksum can detect accidental damage. It does not
   authenticate the sender. Older ZIPs lack these hashes. If the diary totals
   differ, inspect the capture time, source, status and completeness before
   interpreting results. Keep the original file intact.
2. Review the paired and excluded mornings by build. The local-day cutoff for
   the questionnaire and the latest day with readings can differ. Inspect gaps,
   delays, rejections and source changes before considering a formula change.
   Review stored values separately from displayed readings. Stress at export
   uses the current baseline. The tool withholds comparisons with later scores
   if the source, displayed day, UTC offset or revision changes during the export or a refresh is active.
   A switch between check-in and export can still confound comparisons.
3. Check [the full checklist](#what-the-architect-does-with-a-file-the-checklist),
   then choose one issue to reproduce. Save a private note with the app build,
   last studied date, input source, excluded observations, one proposed change,
   comparison method, independent future period and reasons to reject it.
   Use the same inputs for both candidates. If there are no independent later
   observations yet, leave the result open.
4. On the next requested review, identify new dates and corrections separately.
   Never use earlier observations as independent proof. Validate on generated
   controls, a public reference where available, and later held-out observations.
   Report both missed readings and error. Prefer the unchanged rule when proof is
   weak. Record the result privately, including any failed idea. Retain only
   invented examples and public evidence in source control.

For follow-up reviews, add `--previous /path/to/earlier/private-review/review.json`
to the full reader command. Confirm the same wearer and the correct order first.
Shared capture times provide a continuity check, never proof of identity. The tool
rejects conflicting known simulator or demo flags, mismatched demonstration
files and histories with no overlapping capture. Missing legacy flags are unknown.
It uses the later of the two earlier cutoff dates, keeps corrections and late
entries separate, and excludes the unfinished day from new full-day coverage.
It reports new eligible comparisons and revisions only when both exports have
stable transfer conditions, verified file lists and matching diary totals.
The method still needs an independent evaluation plan.

**Stored values by source** compares daily values from each exact storage key
with the displayed values. Keep the `storedSources` entries separate, including
on a switch between two straps. The numbers label sources only within one
report. Two matching values do not establish which source won. Missing displayed
values stay missing. The raw record remains available for diagnosing gaps.
Historical edits can change the previous 28 days of evidence.

The reviewer starts with [the AI review guide](ai-review.md).
Run `python3.12 -I dist/tools/test_full_review.py` for the archive, source
selection, comparison and privacy checks using generated records.

## How to act on a summary

- Review exclusions first. Many manual or pending mornings call for a test of the
  offer, the sync and the wake date. A missing Stress value can mean insufficient
  history. Missing readings and unanswered questions have different denominators.
- Test sleep feedback against the **shown** window. Reproduce the event with
  generated blocks, an explicit nap, a source change and a day boundary. Keep
  estimates in the diary. Avoid moving stored boundaries based on a rating.
- Compare absolute errors on the same held mornings within each measure. Do similar
  scores help more than the wearer's usual rating? Review wins, ties and losses.
  A constant score has to tie. Ratings describe experience. They cannot validate HRV,
  sleep stages, blood oxygen or a diagnosis. Missing days can be selective.
- Write one testable prediction in private before a change. Record the build and
  source, the exact rule, primary outcome, likely harm and a stop condition. Reserve
  later mornings for a fresh test. A summary is cumulative and has no dates. If
  independent periods cannot be established, report them as overlapping and do not
  claim a before-and-after improvement. Compare the candidate and the unchanged
  baseline on the same future inputs when possible.
- Reproduce a failure before changing the app. Use a public or synthetic reference,
  a negative control and a regression test. A shared calculation requires matching
  Swift and Kotlin results. Run the measurement suite, normal release checks and a
  UI walk. Keep weak candidates as diagnostics. Revert or discard any change that
  increases missing values, mixes sources or harms held-out performance.
- After publication, keep the exact version and evaluation plan. Check fresh evidence
  at the next requested review. A new build starts a separate comparison. A strap
  change within one build is a possible confound. No health score, advice threshold
  or radio timing changes itself. Never publish personal counts, diary excerpts or
  report files. A public regression test uses invented inputs.

The [method review](../audits/personal-review-2026-12-28.md) describes the tests,
limitations and calculation. A separate [measurement review](../audits/measurement-review-2026-12-28.md)
covers the earlier changes.

## What the developer file holds (`noop-lab-yyMMdd-HHmm.zip`)

| Entry | What | Why the developer needs it |
|---|---|---|
| `README.md` | What each entry is, the check-in questions, how to read it | A new agent can start from the file alone |
| `review-map.json` (schema 1) | Table names, counts, columns, time units, joins, simulator and demo flags, settings presence, published build revision | Compare with the actual backup before interpreting raw data |
| `device.json` (schema 1) | On-demand phone or Mac state and timing, plus available iOS app performance windows | Diagnose resource pressure, interrupted work and slow operations without inferring battery drain from two points |
| `export-index.json` | File names, byte lengths and SHA-256 digests for all other entries | Check for missing or changed bytes before use |
| `lab.json` (detail version 2) | Capture state at both ends, battery samples, resolved daily values, local dates, compact comparison and omissions | Distinguish missing history from a delayed sync or a changed reading |
| `lab.json` (schema 1) | App and device facts, the settings the algorithms read (age, sex, height, weight, HRmax), the strap model, check-in counts, **retrospective Stress** using the baseline at export, optional nap feedback from 441, **what Simple Trends says** for every range and chart, **the week**: the engine's sentences and balance beside Simple mode's lines, chips and adherence, the Workouts "Last 7 days" figures | What the app concluded at export time, which the backup alone cannot say without running the app |
| `noop-backup.noopbak` | The verified backup: `noop-backup.sqlite` (raw streams, day rows, sleep sessions with corrections beside detected times, workouts, journal) and `settings.json` | Replay: every algorithm can be re-run offline on the real data |
| `report.txt`, `meta.json`, raw capture, last crash | The Test Centre diagnostics, with best-effort redaction and a 20 MB limit on this part only | What the strap and the app did: syncs, drops, clock drift, decoding |

## What a report can establish

The fuller ZIP includes the same compact review as `checkInReview` in `lab.json` when
available. Use the morning snapshot for comparisons and treat the current baseline
as a retrospective calculation. `lab.py` extracts to a fresh, private directory each
time. `--details` writes a private AI brief, two JSON files and an optional HTML view. Keep all output private. The
interval check uses the app's timed pairing rules on the entire session. The nightly
score can use other periods. Use the night lab for a like-for-like comparison.

The Test Centre switch defaults to off. Automatic check-ins run in the foreground from 04:00 or 90 minutes before the usual wake time, whichever is later, until 14:00. “Not now” snoozes for an hour. “Skip today” suppresses the prompt for that day. A manual check-in is possible through Test Centre.

- **Build 441.** Rested, slept well and relaxed accept 1–5 or “Not sure”. An uncertain answer counts as completed and has no numeric value. Do not assign a midpoint or zero. The timing question is optional. It asks for agreement within about half an hour when a qualifying night is available. If wrong, the wearer can estimate going to bed and getting up in quarter hours or leave either unknown. These are diary estimates. They do not edit the measured sleep. For Simple mode only, a same-day rested answer of 1 or 2 can soften otherwise upbeat guidance. It cannot change a score.
- **Build 446.** Keep the night that was offered. At save time compare the stored source and dashboard revision with the ones at presentation. If either changed, keep the answers and approximate times, mark the record as updating and omit the score snapshot. A missing score in this case cannot be read as a zero. The [sync review](../audits/sync-and-battery-2026-12-25.md) explains why.
- **Storage.** The keys stay compatible with earlier backups. One journal write includes the answers and a versioned JSON note on the rested row (`NOOP check-in v1 `). It holds the time of save, manual and updating flags, optional same-day scores, displayed boundaries, timing judgment and optional local clock estimates in minutes. This is a save-time observation. It cannot prove which score was seen. Separate manual, updating and missing readings. Compare with export-time values to measure revisions. When more than one session qualifies on one date the night lab assigns one rating to the longest, breaking ties by earliest end.
- **Nap feedback.** At most one distinct candidate per local day. Ask about a rounded midpoint. Only Yes adds the detected interval. Keep the candidate, answer and answer time for the last 300 responses in local preferences and the voluntary developer file under `napFeedback`. Older files have no such field. Unknowns, skipped questions and explicit negatives are different.

**Research context**

- Self-reported well-being tracks acute and chronic training load more sensitively and consistently than
    common objective measures (Saw, Main and Gastin, Br J Sports Med 2016;50:281-291, systematic review of 56
    studies; read at abstract level). The short morning form scores a few items 1 to 5 (McLean et al., Int J
    Sports Physiol Perform 2010;5:367-383). Three items, one per morning number: rested ↔ Charge, slept well ↔
    Rest, relaxed ↔ Stress.
- Rank agreement over weeks can describe how the score follows a single wearer’s experience. It cannot establish physiological accuracy.
- **Sleep times**: NOOP already lets the wearer correct a night on the Sleep tab and keeps the detected onset
  beside the corrected one (`CachedSleepSession.startTs` immutable, `startTsAdjusted`, `userEdited`, #318).
  Timing feedback flags nights for review. Only the separate Sleep tab editor writes corrections in build 441. The wearer’s estimate cannot establish the exact minute.
  Limit: a corrected **wake** time replaces the detected one, so wake errors show only as "Wrong" answers
  (preserving the detected wake would need a migration and its Room twin; a candidate for later).

## What the architect does with a file (the checklist)

1. When the owner confirms the AirDrop, locate the new `noop-lab-*.zip` in Downloads or the private inbox.
   Exclude simulator demos. Copy it if needed into `dist/private/inbox/`
   (`~/Developer/noop/noop-private-utku/inbox/`). Run `lab.py --details` and review the complete output.
2. Data health: rows per table, days covered, raw streams present (`hrSample`, `rrInterval`, `spo2Sample`,
   `respSample`, `skinTempSample`, `rawBatch`), the strap log's drops and syncs. Anything missing on a WHOOP 5.0
   is a bug candidate (upstream says 5.0's deeper metrics "are still being figured out").
3. Compare the saved settings with the live profile and the most recent calibration. Investigate discrepancies before changing any formula. Compare eligible same-day check-ins against Charge, Rest and Stress (Spearman, n); "Wrong" sleep mornings and corrected onsets.
4. Findings: S12 (Stress band shares), S14 (how often Trends says up or down on real months), F23 (engine
   balance against Simple adherence), anything new.
   Then run the [night lab](../tools/night-lab/README.md) on the file's database: shipped HRV, resting heart
   rate and breathing beside the candidate methods, against a chest-strap night when one is in the file.
5. Keep all personal observations, including aggregates, in the private folder. Publish only the
   general failure, a synthetic reproduction, the fix and the tests.

## Interpreting step calibration, 25 Dec

The windows in `lab.json` come from the last completed attempt and can be newer than the last successful
fit. They are capped at 300 and carry no strap ID. The private report checks non-overlap, eligibility,
the nearest-rank median, spread, phone count, window count and time bounds against the saved result.
A match does not establish which setting was applied when a day was scored. A disagreement can be a
manual override, later failed comparison or different device. Inspect these before changing any estimate.
See the [synthetic step experiment](../audits/morning-evidence-2026-12-25.md#why-a-step-recalibration-cannot-safely-rewrite-every-old-day).
No new fields, uploads or check-in questions are needed.

## Ideas for later (each its own change)

- Workout effort rating after each session (session RPE x duration, Foster et al. 2001) against Effort.
- Preserve the detected wake time when the wearer corrects it (migration + Room twin).
- A raw-capture night on the WHOOP 5.0 (Test Centre raw data collector, already in the app) for PPG-based HRV
  and respiration work; ask Utku only with a defined question, it costs strap battery.
- Per-night stream coverage is in `lab.py` (written against the simulator's empty tables, `hrSample`,
  `rrInterval`, `spo2Sample`, `respSample`, `skinTempSample`): check it on the first real file.

## Record of engineering decisions

- 29 Dec 2026. The Apple full ZIP is a private handoff to an authorized AI or human
  reviewer. The reviewer does the analysis. No public sample or separate website.
  The on-demand device file adds resource snapshots, elapsed preparation stages
  and any available iOS app performance windows. Keep times, source keys,
  diagnostics, raw measurements and all derived evidence private.

- 29 Dec 2026. Full review is the default for in-depth feedback. Keep the optional
  totals-only file and manual handoff. Apple builds 451 and 208 add the detailed
  export and protect the database during backup. Retain health and radio rules.

- 14 Dec 2026. Completed the planned review privately. The previous file cannot reconstruct save-time scores. Build 441 records them where available. See the [independent tests](../audits/whoop5-2026-12-14/feedback.md). No new review date is scheduled.

- 27 Nov 2026 (chat 10): the check-in rebuilt as above; `lab.json` gained `stepCalibration` (the divisor in use,
  the last iPhone calibration and its paired 15-minute windows, `StepCalibration`). **No file is coming for now:**
  Utku declined (he wore the strap irregularly and will start fresh with the final build); do not ask for one
  until he offers it ([Rules](../RULES.md#settled-decisions), 27 Nov). The loop resumes after the fresh start.

- 26 Nov 2026: built (F1, `feat/developer-loop` `fc708070`, then `f1f90978`: the check-in is offered only while
  the app is active, because iOS wakes NOOP in the background for syncs and an offer then would use up the
  morning unseen). Checked in the simulator: the sheet before the scores, all four answers stored, the sleep
  question reading last night from the store (the in-memory list was empty at launch), the file made and read
  back by `lab.py`. No real file yet.
