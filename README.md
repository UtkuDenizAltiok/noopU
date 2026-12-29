<p align="center">
  <a href="https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest"><img src="docs/assets/noopu/hero.png" width="100%" alt="noopU for iPhone, Android and Mac. Today shows Charge, Effort and Rest. Sleep shows the night behind the score."></a>
</p>

<p align="center">
  <strong><a href="https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest">Download noopU</a></strong> ·
  <a href="docs/INSTALL.md">Install or update</a> ·
  <a href="docs/HARDWARE.md">Check your strap</a> ·
  <a href="docs/READINGS.md">Understand your scores</a> ·
  <a href="https://github.com/UtkuDenizAltiok/noopU/blob/handbook/examples/README.md">Sample report</a> ·
  <a href="SUPPORT.md">Get help</a>
</p>

# noopU

**Read your WHOOP strap over Bluetooth and keep a history on your own device.** Open Today to see how you slept, how your morning compares with your usual range and how much Effort you’ve recorded. Pairing, storage and the core calculations work offline. You don’t need a noopU account.

This is **Utku Deniz Altiok’s independent continuation of NOOP 13**, based on the original [NOOP 12.0.0](https://github.com/ryanbr/noop). The name is now **noopU**. This repository maintains its own builds, documentation and release history.

> [!IMPORTANT]
> **Updating from this project’s NOOP 13?** Keep your app installed and make a private backup first. The old updater may miss the new name. [Install the new build directly](docs/INSTALL.md) with the same Apple ID or Android variant. If you use another fork, check its identity before installing over it.

## Get the testing build

**13.0.0** · [What changed](docs/releases/v13.0.0.md) · [All files and SHA-256 checksums](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest)

| Platform | Download | Installation |
| --- | --- | --- |
| iPhone and iPad · 17+ | [IPA · 452](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-ios-unsigned-v13.0.0.ipa) | Sign with [AltStore or SideStore](docs/INSTALL.md#iphone). Includes widgets. Apple Watch is available in source. |
| Android · 8+ | [APK · 565](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-android-v13.0.0.apk) | Choose the regular APK for a new installation. The [Debug APK](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-android-debug-v13.0.0.apk) is a separate app. Both use a [public testing key](docs/INSTALL.md#android). |
| Mac · macOS 13+ | [Universal ZIP · 209](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-macos-v13.0.0.zip) | Apple silicon and Intel. [Ad hoc signed and unnotarized](docs/INSTALL.md#mac). |
| Lift Log | [Excel template](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/lift-log-program-template.xlsx) | [Build a program and import it](docs/LIFT_LOG_PROGRAM_IMPORT.md). |

The app downloads keep their original `NOOP-` filenames for saved links. **Use this repository’s release.** The source archives are for developers.

## Start with a night

<table>
<tr>
<td width="33%"><img src="docs/assets/noopu/charge.png" alt="Charge of 49 within the usual range of 37 to 50, with dated readings"></td>
<td width="33%"><img src="docs/assets/noopu/health.png" alt="Health showing five overnight readings and each comparison range"></td>
<td width="33%"><img src="docs/assets/noopu/trends.png" alt="Trends on Monday showing one recorded day and too few days to compare"></td>
</tr>
<tr>
<td valign="top"><strong>Charge</strong><br>See the night behind the number. Here, 49 is Medium and near the top of the wearer’s usual range.</td>
<td valign="top"><strong>Health</strong><br>See which readings were compared, which range was used and what’s missing.</td>
<td valign="top"><strong>Trends</strong><br>Compare the same reading across weeks. Check the number of recorded days before reading a change.</td>
</tr>
</table>

<sub>Captured in the iPhone simulator with the app’s synthetic history. The demo has no live strap. Layout and available features vary by platform.</sub>

- **Today** shows Charge, Effort and Rest. Tap a ring for the detail. Simple mode on iPhone keeps the full controls one tap away.
- **Sleep** separates time asleep, time in bed and estimated need. Review the timeline, naps and overnight readings. On Apple devices, [compare how you feel with morning scores](docs/READINGS.md#morning-check-ins) and choose a full private report or just the totals.
- **Training** tracks live workouts and updates Effort as samples arrive. Switch between 0–100 and 0–21 without changing saved data. Lift Log keeps programs, sets, weights, timers and spreadsheet import.
- **History** combines local records with supported imports. A score supplied by an export can be shown without inventing a point breakdown.
- **Widgets** give a quick view of the selected day. A missing score stays blank. The operating system decides when the screen refreshes.

[Walk through the numbers](docs/READINGS.md) · [Feature reference](docs/FEATURES.md) · [How the calculations work](docs/ANALYTICS.md)

## Before pairing

**WHOOP 4.0** has the most established history path. On **WHOOP 5.0 and MG**, check that a newly recorded interval transfers. Live heart rate can work independently. Firmware, motion coverage and beat intervals affect sleep, HRV and breathing estimates. There is no verified direct blood-oxygen reading from the 5.0 optical stream. Oura ring support is experimental.

[Device compatibility](docs/HARDWARE.md) · [First sync](docs/INSTALL.md#first-sync) · [Common questions](docs/FAQ.md)

## Privacy and limits

noopU operates no health-data server and collects no telemetry. **Automatic update checks contact GitHub by default.** You can turn them off in Settings → About. Optional features, including external coaching and an experimental Android export, can send selected data to a destination you configure. Maps, system health services, installers and backups have their own privacy settings.

Keep check-in summaries, diagnostic ZIPs, logs and backups private. See the [network and storage inventory](docs/PRIVACY_SECURITY.md) and [security reporting policy](SECURITY.md).

noopU is unaffiliated with WHOOP or Oura. Its local estimates can differ from the manufacturers’ scores. It is **not a medical device**. Read the [disclaimer](DISCLAIMER.md) and [terms](TERMS.md).

## Build and contribute

```sh
git clone https://github.com/UtkuDenizAltiok/noopU.git
cd noopU
```

Start with [building from source](docs/BUILD.md), [iOS](docs/IOS.md), [Android](docs/ANDROID.md) or [the code map](AGENTS.md). For changes, read [Contributing](CONTRIBUTING.md) and the [engineering guide](docs/CONTRIBUTING.md). The [project handbook](https://github.com/UtkuDenizAltiok/noopU/tree/handbook) records design decisions, verification and outstanding work.

## Credits and license

**Copyright 2026 NoopApp** · [PolyForm Noncommercial 1.0.0](LICENSE). This project is source-available for noncommercial use. Please preserve the license, copyright notice and credits in copies and forks.

Thanks to the original [NOOP contributors](https://github.com/ryanbr/noop), `johnmiddleton12/my-whoop` for WHOOP 4.0 work, `b-nnett/goose` for 5.0 and MG documentation, `groue/GRDB.swift` for storage and `weichsel/ZIPFoundation` for ZIP handling. The [full attribution](ATTRIBUTION.md) and [third-party notices](NOTICE) cover additional projects and their licenses.
