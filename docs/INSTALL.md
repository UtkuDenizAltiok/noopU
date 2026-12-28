# Install or update noopU

[Download the current testing build](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest) · [First sync](#first-sync) · [Get help](../SUPPORT.md)

**Coming from Utku Deniz Altiok’s NOOP 13? Keep it installed.** Use the direct download for your first update to noopU. Older builds look for the previous project name and can miss this update. Open the app once afterward and check a familiar night and workout.

## Before you start

- If you have history, make a private backup first. On iPhone, open **Settings → Advanced → Backup & restore → Export…**. Keep the resulting `.noopbak` somewhere safe. A CSV export is useful for analysis but omits data needed for a full restore.
- Importing a backup replaces the current records. An ordinary update needs no restore. If you see an unexpected second app or an empty history, stop and check the signing account or Android package before doing anything else.
- **Other NOOP-derived apps can share an identifier.** Back up both sides before switching projects. There is no general guarantee that a different fork can open this database.
- The app name and icon changed. The original `NOOP-` download filenames stay in place for saved links. Use the files under **Assets** on this repository’s release. The source archives are for development.

| Platform | Choose this download |
| --- | --- |
| iPhone or iPad, iOS or iPadOS 17+ | [iPhone IPA](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-ios-unsigned-v13.0.0.ipa) |
| Android 8+ | [Android APK](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-android-v13.0.0.apk) |
| Android developers already using Debug | [Debug APK](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-android-debug-v13.0.0.apk) |
| Mac with Apple silicon or Intel, macOS 13+ | [Universal Mac ZIP](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-macos-v13.0.0.zip) |
| Lift Log | [Excel template](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/lift-log-program-template.xlsx) and [instructions](LIFT_LOG_PROGRAM_IMPORT.md) |

Each public release lists SHA-256 checksums. If a download fails the check, discard it and download again from this repository.

## iPhone

Already have AltStore? Keep it installed. For a first installation, follow the AltStore Classic guide for [Mac](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos) or [Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows). [SideStore](https://sidestore.io/) can also sign the IPA.

1. In Safari, [download the IPA](https://github.com/UtkuDenizAltiok/noopU/releases/download/testing-latest/NOOP-ios-unsigned-v13.0.0.ipa) and save it to **Files**.
2. In **AltStore → My Apps**, tap **+** and choose the IPA. Use the **same Apple ID** as your existing install and keep the widget extension when asked. AltStore signs the app for you.
3. Open **noopU** and check Today. On a new installation, follow the pairing steps below. Allow only the permissions you want to use.

For a free Apple ID, refresh signing within seven days. With AltServer running on your computer, connect over the same network or by cable, then choose **My Apps → Refresh All**. If AltStore itself has expired, reinstall AltStore through AltServer with the original account, then refresh the apps. Leave both apps installed. See [AltStore’s refresh instructions](https://faq.altstore.io/altstore-classic/your-altstore).

### Optional AltStore source

In **Browse → Sources → +**, paste the following address. If you previously added the NOOP 13 source, check its address before adding a duplicate. The identifier of this continuation’s source is unchanged.

```text
https://raw.githubusercontent.com/UtkuDenizAltiok/noopU/main/altstore-source.json
```

[Open the source](https://raw.githubusercontent.com/UtkuDenizAltiok/noopU/main/altstore-source.json) · [Source format](https://faq.altstore.io/developers/make-a-source)

The published IPA includes the iPhone widget. Apple Watch targets are available in source and excluded from this download. Widget updates depend on the app and extension keeping access to the same App Group when re-signed. If the app has data and a widget stays empty, check the extension and App Group before changing anything on the strap. See [iPhone build details](IOS.md).

## Android

Choose the regular APK for a new installation. When updating, match your existing variant. Android treats these two packages as separate apps with separate local data.

| Variant | Package | Use |
| --- | --- | --- |
| Regular | `com.noop.whoop.staging` | Everyday testing |
| Debug | `com.noop.whoop.debug` | Development and diagnostics |

Both APKs use the project’s **public testing key**. That key cannot establish who published a particular file. Use this repository’s release page and check the digest. Keep device safety checks on. Open the downloaded APK and review Android’s installation prompt. If prompted, limit permission to install apps to the app opening this file and revoke that permission afterward.

If Android refuses an update, check the package, signing key and installed version. Deleting the previous app can erase your history. See [Android’s update requirements](https://developer.android.com/google/play/app-updates) and [Play Protect](https://support.google.com/android/answer/2812853).

## Mac

Quit the previous app. Unzip the archive and move **noopU.app** into **Applications**. This release retains the Mac testing identity `com.noopapp.noop.staging`. An older app with a different filename may still be present. Keep it closed while checking your history in noopU.

The universal app is ad hoc signed and unnotarized. If macOS blocks it, verify the source and file first. Only if you trust it, review the app-specific option in **System Settings → Privacy & Security**. Keep Gatekeeper enabled. Follow [Apple’s Mac app safety guidance](https://support.apple.com/en-us/102445) or [build from source](BUILD.md).

## First sync

1. Charge and wake your strap. On a new installation choose **Connect** on Today, or open the device picker. Choose the family that matches your hardware. Use the model-specific instructions in the app.
2. Close competing connections. Put the strap into pairing mode if needed, allow Bluetooth access and accept the system pairing prompt for your own device. Avoid resetting or erasing a strap to troubleshoot a single empty transfer.
3. Check **both** a live pulse and a newly recorded interval in history. An already current band can have nothing new to send. Give the strap time to record while worn, then sync again and inspect the date on Today or Sleep.

**Missing a score?** A pulse, a complete history transfer and a scoreable night are separate things. Follow the [reading guide](READINGS.md) and [troubleshooting steps](../SUPPORT.md).
