<p align="center">
  <a href="https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest"><img src="docs/assets/noopu/hero.png" width="100%" alt="noopU for WHOOP · Today and Sleep in Simple Mode on iPhone"></a>
</p>

<p align="center">
  <strong><a href="https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest">Download noopU</a></strong> ·
  <a href="docs/INSTALL.md">Install</a> ·
  <a href="#the-feedback-loop">Feedback</a> ·
  <a href="SUPPORT.md">Help</a>
</p>

**noopU connects to WHOOP 4.0, 5.0 and MG over Bluetooth.** Track sleep, recovery and workouts on iPhone, Android or Mac. Your device stores your history and calculates your scores. You don’t need a noopU account or subscription.

## What changed from NOOP?

[NOOP 12](https://github.com/ryanbr/noop/releases/tag/v12.0.0) gave us strap sync, sleep tracking, imports, workouts and Lift Log. Utku Deniz Altiok continued the project independently as NOOP 13, now called **noopU**.

- **Simple Mode on iPhone** puts three scores and one suggestion on Today. Tap to see what led to it.
- **Clearer readings** show which night a score belongs to, what’s still syncing and how many days a trend covers.
- **The [feedback loop](#the-feedback-loop) on iPhone and Mac** lets you compare scores with how you feel and investigate missing readings.

## A morning in Simple Mode

**How can Rest be 89 when Charge is only 9?** These iPhone screenshots show the same morning with simulated data. Tap any screen to enlarge it.

<p align="center">
  <a href="docs/assets/noopu/simple-sleep.png"><img width="31%" src="docs/assets/noopu/simple-sleep.png" alt="Sleep shows Rest 89, with 6 hours 37 minutes asleep and 7 hours 26 minutes needed."></a>
  <a href="docs/assets/noopu/simple-today.png"><img width="31%" src="docs/assets/noopu/simple-today.png" alt="Today shows Charge 9, Effort 45 and Rest 89. Your day explains why it suggests an easy day."></a>
  <a href="docs/assets/noopu/simple-charge.png"><img width="31%" src="docs/assets/noopu/simple-charge.png" alt="The Charge screen compares the selected night with the wearer’s recent readings."></a>
</p>

- **Rest** is about sleep. Here the app shows 6 hours 37 minutes asleep and an estimated need of 7 hours 26 minutes.
- **Charge** is a recovery score. Today’s 9 is well below the usual 35–51. Resting heart rate was up and heart rate variability (HRV) was down. That’s why Today suggests an easy day.
- **Effort** tracks how hard your heart has worked today. At 45, you’re already in the suggested range of 19–48.

Tap **ⓘ** on **Your day** to [see the heart readings](docs/assets/noopu/day-guide.png). Tap a ring for details. This Charge score came from an import, so the app can’t explain every point.

Simple Mode is on by default on iPhone. Choose **Show everything on this screen** for more detail or **More → All features** for the full list. Turn off **Simple mode** in Settings to get your layout back. Your scores and history stay the same.

## The feedback loop

**Do you feel as rested as your score suggests?** The optional morning check-in lets you answer before you see the numbers.

1. Turn on **Morning check-in**. In Simple Mode, open **More → Help → Feedback and developer export**. In the full view or on Mac, open **Test Centre**.
2. When prompted, rate how rested and relaxed you feel and how well you slept. You can choose **Not sure**.
3. Once you have enough history, noopU checks whether similar scores predict your answer better than your usual rating. [See an example](docs/READINGS.md#morning-check-ins).

<details>
<summary>See the morning questions and sharing options</summary>

<p align="center">
  <a href="docs/assets/noopu/morning-check-in.png"><img width="32%" src="docs/assets/noopu/morning-check-in.png" alt="Morning check-in asks three questions with ratings from 1 to 5 and a Not sure option."></a>
  <a href="docs/assets/noopu/private-report.png"><img width="39%" src="docs/assets/noopu/private-report.png" alt="Test Centre shows the privacy warning, Create full report button and comparison totals for generated mornings."></a>
</p>

</details>

### How that helps improve noopU

Missing a night? Let sync finish, then choose **Create full report**. The ZIP includes available readings, sync logs, battery and performance details, and a guide to your app version. A developer or AI assistant can trace what arrived, recreate the problem with test data and check a fix.

For example, the report reader used to miss gaps that crossed midnight. We caught that with simulated data. It now follows each device across dates.

> [!WARNING]
> **The ZIP is an unencrypted backup.** It can include health records, locations, journal entries and saved conversations. Share it privately only with someone you trust. Keep it off GitHub and Reddit. Nothing is sent automatically. For totals only, choose **Share check-in summary**.

[Guide for an AI reviewer](https://github.com/UtkuDenizAltiok/noopU/blob/handbook/features/ai-review.md) · [How we tested the ZIP](https://github.com/UtkuDenizAltiok/noopU/blob/handbook/audits/zip-review-2026-12-29.md)

## Sleep, training and history

| Feature | What you can do |
| --- | --- |
| [Sleep](docs/READINGS.md#rest) | Review a nap, correct sleep times and compare time in bed with time asleep. |
| [Health](docs/READINGS.md#health) | See how overnight readings compare with your usual range. Missing values stay blank. |
| [Stress](docs/READINGS.md#stress) | Check the morning estimate and follow changes through the day. |
| [Workouts](docs/READINGS.md#effort) | Follow live Effort on a 0–100 or 0–21 scale. Late readings can update Effort and steps. |
| [Lift Log](docs/LIFT_LOG_PROGRAM_IMPORT.md) | Plan workouts, log sets and weights, time rests or import a spreadsheet. Simple Mode keeps the full editor. |
| [Imports](docs/FEATURES.md#data-sources) | Bring in supported exports and see where a reading came from. |

[All features](docs/FEATURES.md) · [How the scores work](docs/ANALYTICS.md) · [What’s new in version 13](docs/releases/v13.0.0.md)

## Get noopU

**13.0.0 testing build** · [Release notes and checksums](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest) · [Installation guide](docs/INSTALL.md)

- **iPhone and iPad** (iOS or iPadOS 17+) · [IPA · 455](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-ios-unsigned-v13.0.0.ipa) · Sign with [AltStore or SideStore](docs/INSTALL.md#iphone). Keep the widget. Apple Watch is available in source only.
- **Android 8+** · [APK · 567](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-android-v13.0.0.apk) · Use this for a first install. The [Debug APK](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-android-debug-v13.0.0.apk) is separate. Both use a [public test key](docs/INSTALL.md#android).
- **macOS 13+** · [Universal ZIP · 212](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-macos-v13.0.0.zip) · Apple silicon and Intel. [Ad hoc signed and unnotarized](docs/INSTALL.md#mac).
- **Lift Log** · [Excel template](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/lift-log-program-template.xlsx) · [Import a training program](docs/LIFT_LOG_PROGRAM_IMPORT.md).

**Updating from this project’s NOOP 13?** Make a private backup. Keep the app installed and use the same Apple ID or Android variant. The files still start with `NOOP-`. [Switching from a different fork?](docs/FAQ.md#is-this-the-noop-i-already-have)

**Before pairing**, [check your strap and firmware](docs/HARDWARE.md). WHOOP 4.0 has the most established support. On **5.0 and MG**, a live pulse can appear before any history arrives. [Check for a new saved reading](docs/INSTALL.md#first-sync). Firmware can limit sleep and HRV. Direct blood oxygen readings on 5.0 and MG are unverified.

## Privacy and limits

Pairing and scoring work offline. noopU runs no health-data server and collects no telemetry. Update checks contact GitHub unless you turn them off in **Settings → About**. Optional coaching and exports can send data to services you choose.

noopU is independent of WHOOP and Oura. Its estimates can differ from their scores. It is **not a medical device**.

[Privacy and storage](docs/PRIVACY_SECURITY.md) · [Security](SECURITY.md) · [Disclaimer](DISCLAIMER.md) · [Terms](TERMS.md)

## Build and contribute

[Build from source](docs/BUILD.md) · [iOS and Apple Watch](docs/IOS.md) · [Android](docs/ANDROID.md) · [Contributing](CONTRIBUTING.md) · [Project handbook](https://github.com/UtkuDenizAltiok/noopU/tree/handbook)

## Credits and license

**Copyright 2026 NoopApp** · [PolyForm Noncommercial 1.0.0](LICENSE). This project is source-available for noncommercial use. Please preserve the license, copyright notice and credits in copies and forks.

Thanks to the original [NOOP contributors](https://github.com/ryanbr/noop), `johnmiddleton12/my-whoop` for WHOOP 4.0 work, `b-nnett/goose` for 5.0 and MG documentation, `groue/GRDB.swift` for storage and `weichsel/ZIPFoundation` for ZIP handling. The [full attribution](ATTRIBUTION.md) and [third-party notices](NOTICE) cover additional projects and their licenses.
