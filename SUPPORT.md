# Get help with noopU

[Current release](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest) · [Installation](docs/INSTALL.md) · [Hardware](docs/HARDWARE.md) · [Reading guide](docs/READINGS.md) · [FAQ](docs/FAQ.md)

**Protect your history first.** Keep your existing app installed. Export a private backup before changing signing accounts, switching Android variants, importing a backup or moving between projects. A backup restore replaces local records. A CSV or diagnostic ZIP cannot restore the app.

## Find the symptom

| What you see | What to try |
| --- | --- |
| The update is missing | Download from this project’s release. Match your previous Apple ID or Android variant. The old NOOP 13 updater may miss the new name. |
| The new app looks empty | Close the new copy. Check which signed app or Android package holds your history. Avoid restoring over it. |
| No strap appears | Check Bluetooth permission, charge and the selected model. Close competing connections and follow the pairing steps on the device screen. |
| A live pulse, but no history | Verify the selected device, then stay in the app through a transfer. Check for a newly recorded interval after wearing the strap. See [5.0 / MG limits](docs/HARDWARE.md#whoop-50-and-mg). |
| A transfer completed but a day is missing | Compare the newest timestamp with the missing interval. A finished transfer can be empty or contain gaps. Avoid resetting the strap. |
| Calibrating or a dash | Check the date on Sleep and the available overnight inputs. Allow enough recorded nights to establish a baseline. A missing value is distinct from zero. |
| An unexpected score or unit | Check the source, whether a prior date is shown, the chosen Effort scale and the [score explanation](docs/READINGS.md). |
| A missing iPhone widget | Keep the widget extension when signing. Open noopU once. Check whether the signer supports the shared App Group. The system sets the widget refresh schedule. |
| A slow first launch after an import | Give local processing time to finish. Check the newest night before repeating the import. Repeating a large import can add work without filling missing data. |

## Describe a reproducible problem

Use this repository’s reporting options when available. Please keep noopU questions here, separate from the original NOOP maintainers, other forks and hardware manufacturers.

A useful report gives the app version and build, platform and OS version, device family, steps, expected result and actual result. Use relative times and a **fictional example**. For example, “With demo data, I changed Effort from 0–100 to 0–21. Today changed after reopening, but the widget still showed a percentage.”

**Keep files private.** Never post a `.noopbak`, Test Centre ZIP, strap log, database, report text, full export, location, screenshot of health history, serial number or token. Even redacted reports can contain sensitive details. Review lists large attachments by name. Sharing opens the system menu. Copying diagnostic text is a separate action. Check the destination yourself.

For a security or privacy concern, follow the [security policy](SECURITY.md). For a contribution, start with [the development guide](CONTRIBUTING.md).
