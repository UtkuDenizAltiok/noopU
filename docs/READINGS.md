# Understanding your readings

[Today](#today) · [Charge](#charge) · [Effort](#effort) · [Rest](#rest) · [Health](#health) · [Steps](#steps) · [Stress](#stress) · [Morning check-ins](#morning-check-ins)

## Today

First check the **day**, the **source** and the **unit**. A pulse arriving now, a night saved by the strap and an imported daily score are three different records. If the app shows a date under a score, that date belongs to the reading. An empty space means there isn’t enough information to show a value. A measured zero stays zero.

Today normally switches days at **4 a.m. local time**, including when daylight saving changes. If a new sleep has already been recorded between midnight and 4 a.m., Today can show that night early. Stored samples keep their own timestamps. A graph drawn for a calendar day can start at midnight.

On iPhone, tap a ring for its detail page. In Simple mode, the word underneath opens an explanation. Use **Show everything on this screen** for the full controls. Other platforms have their own navigation.

## Charge

**How does last night compare with your recent nights?** Charge is a recovery score out of 100. The local model combines the signals available from sleep, heart-rate variability and resting heart rate. It needs enough usable nights to learn your baseline. Four valid nights start a provisional baseline. Fourteen valid nights give the baseline more support. A calendar week with gaps is less information than seven recorded nights.

<img src="assets/noopu/charge.png" width="280" alt="Example Charge of 49 with a Medium label, inside the wearer’s usual range of 37 to 50. The saved score is imported.">

In this example, **49 is Medium and near the top of the usual range**. Medium describes where 49 falls on the 0–100 scale. The shaded band, 37–50, shows the middle half of this wearer’s scores in the preceding 30 days. Tuesday’s 29 was below that band. Monday’s 49 is inside it.

- **Your readings** keeps one night together. A blank respiratory rate doesn’t borrow the previous night’s number.
- **Point changes** require the original local result and inputs that reproduce it. An import can contain a final score without the calculations behind it. A missing explanation does not invalidate the saved score.
- **Readiness** is separate. Its guidance compares the night with 30 days of personal history. Local Charge uses a shorter 21-day reference. The 30-day band in the picture describes past scores. It does not recalculate Charge.

## Effort

**How hard has your heart worked?** Effort adds up cardiovascular load. The app accounts for time, heart rate, the available history and your profile. A quiet period with no samples can be a gap. A live workout is provisional until the recording is complete. Weight, sets and repetitions stay in Lift Log, since heart rate alone cannot describe the weight lifted.

Choose a **0–100** or **0–21** display in Settings. The saved value is on the 100-point scale. The shorter scale multiplies that value by 21/100 before rounding. For example, 67.68 displays as **68** or **14.2**. Switching the display leaves history intact. WHOOP describes its own [Strain calculation](https://www.whoop.com/us/en/thelocker/how-does-whoop-strain-work-101/). A similar scale does not imply equal algorithms.

The suggested Effort range is optional guidance. On Simple Today, a missing, carried or still-arriving Charge, or conflicting morning signals, can leave it hidden. Read **So far** as progress through today. A larger number means more cardiovascular work. Whether that was the goal depends on the day.

### Looking back at a week

In the [Monday example](assets/noopu/trends.png), **1 of 7** means one day has readings. With just one day, the averages are the same as [Today](assets/noopu/today.png). Charge is 49, Effort is 34 and Rest is 93. The saved Rest score counts even if a local calculation would give a different answer.

The training comparison uses only **finished days with both Charge and Effort**. Monday is still in progress. On Sunday, up to six finished days can count. A week-to-week change needs the same measurement on at least three days in each week. If the previous average was zero, the comparison shows points instead of a percentage.

### Finding the right workouts

The workout log counts local calendar dates. **7D** ends today and includes the previous six dates, even across a clock change. If that period has no matching sessions, the list widens and names the longer period. The heart-rate recovery chart uses at most the last 90 days. With **All** selected, older sessions are still available in the log.

## Rest

**How did last night go?** Rest is a score. Time asleep and time in bed are durations. Sleep need is an estimate. In the [Sleep example](assets/noopu/sleep.png), 7 h 11 min asleep against 7 h 44 min needed is a shortfall of **33 minutes**. The wearer spent 7 h 34 min in bed, including 23 minutes before sleep. The imported Rest score is 93. Check the source label for an imported performance score or sleep need.

Wrist estimates can mistake still, awake time for sleep, and quiet periods for a nap. Stages are estimates. Confirm the approximate times only when you know them. **Not sure** is useful. The [AASM guideline on actigraphy](https://pubmed.ncbi.nlm.nih.gov/29991437/) describes what movement-based sleep estimates can and cannot establish.

### Which nights count

The Hours asleep chart uses up to **30 recorded nights** through the current reading day. Its dates can span more than a month. A missing date has no bar and contributes no minutes to the average. If all 30 bars show 8 hours, the average is 8 hours even if an earlier night was short. The separate sleep-debt calculation keeps its 14-night window.

When a measurement uses one decimal place, noopU converts units first. For example, a recorded change of 0.25 °C is 0.45 °F. Those changes display as 0.3 °C or 0.5 °F. Switching units leaves the saved reading alone.

## Health

**Readings in range** means the values that could be compared are inside the ranges shown. Look at the count. Comparing three of five leaves two unanswered. A range might describe your own nights or a general reference. Neither is a medical clearance.

In the [Today example](assets/noopu/today.png), the time between heartbeats varied less than usual. Open [Stress](assets/noopu/stress.png) to see the numbers. HRV was **66 ms**, 16 ms below the wearer’s recent average. [Health](assets/noopu/health.png) shows a range of **54–108 ms** for the same night. A reading can fall below your average while staying inside the range where most of your readings fall. The messages answer different questions.

| Reading | What to check |
| --- | --- |
| Resting heart rate, bpm | The lowest sustained overnight rate can differ from the average across the entire night. Compare like with like. |
| Heart-rate variability, ms | The calculation needs intervals between beats. A pulse in bpm is insufficient. Check the HRV method and time window before comparing two apps. |
| Breathing rate, breaths/min | The estimate needs a sufficiently clean sequence of intervals. Check the night beside the value. |
| Blood oxygen, % | An imported reading and an experimental signal have different sources. An unverified candidate is excluded from the range verdict. See the [FDA’s guidance on limitations](https://www.fda.gov/medical-devices/products-and-medical-procedures/pulse-oximeters). |
| Skin temperature | “+0.1 °C” is a difference from a reference. An absolute skin reading and a change use different comparisons. Neither is a core-temperature measurement. |

The latest nightly HRV, resting rate and breathing tiles can carry a dated reading for up to seven days. Sparse imported data can have an older source date. Open the detail before treating a value as current. An undated widget leaves old scores blank. The operating system controls when it redraws.

### Why a short HRV check can look different

Compare a one-minute check with other short checks taken while still, at a similar time of day. For your overnight trend, compare nights with the same HRV settings.

**Detecting one beat late can make two intervals look unusual.** The first interval gets longer and the next one gets shorter. The average pulse can stay the same. RMSSD measures the changes between neighboring intervals, so it can rise even when the number of beats looks right. The effect of a single timing error is usually smaller over a longer window. Repeated errors can still affect it. See [research on interval timing](https://pubmed.ncbi.nlm.nih.gov/31314618/) and [a study of overnight readings on an earlier WHOOP model](https://pmc.ncbi.nlm.nih.gov/articles/PMC8160717/).

## Steps

The strap’s motion history feeds a local walking estimate. Coverage, arm movement, the selected device and any calibration affect the result. When older samples arrive, a partly recorded walking sequence can become countable. Calibration applies to the total before the last rounding step. Compare the same walk on the same day before changing the adjustment. [WHOOP also describes its steps as an estimate](https://www.whoop.com/us/en/thelocker/how-whoop-counts-steps/).

**Which day does a walk belong to?** By default, Steps and in-progress Effort start again at the beginning of your main sleep. With the midnight option, they use a calendar day. This counting window is separate from the 4 a.m. switch on Today.

After travel or a clock change, recalculating a night in two parts can group them differently. That can move the start of the step day even when the saved sleep times are unchanged. Check the two sleep periods and the selected day before adjusting calibration.

On iPhone, step calibration compares completed 15-minute walks with the phone’s step counter. Each qualifying period needs at least 500 phone steps, 100 strap ticks and an unbroken counter record. The app needs eight separate periods and checks that their ratios agree. Repeated or overlapping walks cannot establish a calibration. Carrying the phone matters.

## Stress

**Morning Stress** uses a saved daily score when available. The local estimate compares resting heart rate, heart-rate variability (HRV) or both with up to 30 earlier daily records. The trend applies the same reference to the estimates on the chart. Saved scores stay as recorded.

For example, if the only two earlier resting heart rates were 54 and 56 bpm, a new reading of 55 is right at the average. With no other input, that gives **1.5 out of 3**. If the only earlier readings were both 55, there is no variation to compare against. In that case noopU waits for more data. A saved 1.5 is still a valid reading.

**Daytime Stress** uses heart-rate history and available context. You can see the timeline even without a morning score. Missing samples don’t establish calm. A history import can change your personal reference and the curve for the day. Exercise can affect stress estimates, and heart readings alone cannot tell how you feel. See the studies on [exercise and wearable estimates](https://pubmed.ncbi.nlm.nih.gov/42710527/) and [HRV and perceived stress](https://pubmed.ncbi.nlm.nih.gov/35925662/).

## Morning check-ins

**Do your scores line up with how you feel?** On iPhone and Mac you can review that question privately. On Mac 207 or later, select **Test Centre** in the sidebar. On iPhone, open **More → Test Centre**, or **More → Help → Feedback and developer export** in Simple mode. Turn on **Morning check-in**. It starts off. **Answer now** opens it manually and replaces that day’s answers. For comparison, wait for the automatic morning prompt.

1. Answer when the app asks in the morning. Rate how rested you feel, how well you slept and how relaxed you feel. Choose **Not sure** for anything you can’t judge. That answer stays blank in the comparison. A measured zero still counts.
2. Check the sleep times if shown. Rough estimates stay in the journal. Make a correction on Sleep if you want to edit the night itself. With older imported nights, a new completed night can still come from the strap.
3. Return to **Morning check-in** to see how many mornings have a score and an answer together and how many could be compared. If readings are updating, you can save answers alone or choose **Not now** to try again in an hour.

### How the comparison works

For each morning, noopU uses up to 28 earlier calendar days. With at least seven usable pairs for the same measure, it compares two guesses for today’s rating.

| Guess | Earlier ratings used |
|---|---|
| Your usual rating | Median of all the usable ratings |
| Rating on similar days | Median of the five closest scores’ ratings, including all ties for fifth |

For example, if you answer **4**, your usual rating is **3**, and the similar days suggest **4**, the first guess missed by one point and the second by zero. The report totals these absolute errors separately for Charge and feeling rested, Rest and sleep quality, and Stress and feeling relaxed. It evaluates a morning before using it as history for later mornings.

The summary covers 90 days. Each measure uses only automatic check-ins with a saved score from this app build. The first count includes mornings with at least one pair, even while you are building history. The second requires at least one comparison. A manual replacement, a sync in progress or a change of source while answering can leave a day out. An update starts a new comparison history. Your previous journal answers stay saved. If you switch straps, keep that change in mind when interpreting a summary.

These results describe patterns in your answers. They cannot establish sensor accuracy or diagnose a condition. This comparison leaves scores and advice alone.

### Sharing the small file

After a check-in in this build, **Share check-in summary** opens the share or save panel for `noopU-check-in-summary.json`. It contains the build, comparison settings, counts, totals for sleep timing feedback and prediction errors. It leaves out dates, individual ratings, readings, identifiers, notes and the backup. A small total can still reveal an answer. Keep it private. Sharing is optional.

### Full private report

This ZIP gives a reviewer or an AI assistant the evidence to reproduce problems and test improvements. The [AI review guide](https://github.com/UtkuDenizAltiok/noopU/blob/handbook/features/ai-review.md) explains how to use the original readings, diary, saved scores and transfer diagnostics together. The reviewer runs the checks. You do not need to prepare a summary.

The ZIP includes device conditions and report preparation times. On iPhone it includes available iOS reports for this app, such as CPU time, peak memory, hangs, startup time and background activity. It distinguishes the phone battery from the strap battery. A single export cannot measure battery drain. Missing iOS history stays unavailable. The app reads these figures when you create the report and never sends it automatically.

For a detailed review, let the strap finish syncing, then choose **Create full report** at the top of the Test Centre. You can do this even before your first check-in. Use the share panel to AirDrop the ZIP to your own Mac, or save it somewhere private. Nothing is sent automatically.

The unencrypted file contains your backup, settings, journal, workouts, sync logs and the readings available to the app. Its separate daily history records what the app resolved at export time. A score saved with a morning answer stays separate, even if a later sync changes the reading. Missing values stay missing. The report flags changes during export, interrupted check-ins and gaps in the available readings. A file list with checksums helps detect an incomplete transfer.

Start with `README.md` inside the ZIP. The `review-map.json` file lists table names, columns and row counts from the same database snapshot that you receive. It explains how to join records and interpret timestamps. Check the dates, source and actual samples behind each score. A connection at export does not establish where older readings came from. Missing heart or beat records limit what a reviewer can reconstruct. A simulator or demo session may contain imported private history.

Keep the ZIP and any reports made from it private. Use **Share check-in summary** if totals are enough.

---

All images use synthetic demo data. noopU is a personal tracking tool. Its estimates are not clinically validated. See the [disclaimer](../DISCLAIMER.md), [hardware limits](HARDWARE.md), [calculation details](ANALYTICS.md) and [troubleshooting guide](../SUPPORT.md).
