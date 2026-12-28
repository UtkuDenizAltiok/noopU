# Device compatibility

[Installation](INSTALL.md) · [Connection help](../SUPPORT.md) · [Readings](READINGS.md)

A model name is only the starting point. Firmware, available records and Bluetooth permissions affect what the app can read. This page describes the code and earlier device reports. The current release was tested in software.

| Hardware | What to expect | What to check first |
| --- | --- | --- |
| WHOOP 4.0 | Established path for pulse, recorded history and local analysis | Look for a new interval after the first transfer. A personal baseline takes several nights. |
| WHOOP 5.0 and MG | Live heart rate and a separate history path. Available fields depend on firmware and record layout. | Verify that a new saved interval appears. Live heart rate alone is insufficient. |
| Oura rings | Experimental code for selected models and builds, with the most evidence on Gen3 | Read the [ring limits](#oura-rings) before attempting a new pairing. |
| Imports without a strap | Explore records from supported exports. Scores and stages can come directly from a file. | Check the source and the last date in the file. Imports do not create a live connection. |

## WHOOP 5.0 and MG

Choose **WHOOP 5.0 / MG** before scanning. Close other apps or devices actively using the strap. Follow the model’s pairing instructions and approve the system Bluetooth prompt. Changing the pairing can mean you need to pair the original app again later. A heart-rate broadcast can work without a usable history connection.

If you see a pulse but no new day, stay in the app through the next transfer. Check the newest saved time after recording some activity. A completed transfer with nothing new can be normal. Check for gaps inside the interval as well.

| Field | Limits on direct 5.0 / MG history |
| --- | --- |
| Sleep and stages | A heart-rate fallback can operate with sparse motion. Timing and especially stages are approximate. |
| HRV and breathing rate | Require enough usable beat intervals. Minute-by-minute pulse averages cannot replace them. |
| Skin temperature | Some historical layouts provide a usable reading. Check whether the displayed value is absolute or a change. |
| Blood oxygen | There is no verified local saturation reading from the multiplexed optical stream. An experimental candidate stays out of Health range checks. |
| Steps | An estimate from available motion. Missing history or a later repair can change the total. |
| MG-specific functions | Connecting a strap does not establish access to a manufacturer service or regulated health feature. |

**Before buying a used strap**, check the exact firmware and whether newly recorded history transfers, with the owner’s permission. Respect the previous wearer’s data. [Community compatibility reports](https://github.com/OpenStrap/edge#whoop-firmware-compatibility) list individual cases. They cannot guarantee another band will work. noopU does not supply or install WHOOP firmware.

## Oura rings

Ring support is experimental and can be hidden by build or feature settings. Most direct observations were on Gen3. There are earlier reports for Ring 5 and limited evidence for Ring 4. Treat each model and firmware combination separately.

- Overnight heart rate can be reconstructed from banked records. Sleep stages can come from the ring’s own timeline. Temperature, motion and wear status depend on the available records.
- Live pulse can be intermittent. Aggregated records do not provide the beat timing needed for reliable RMSSD, SDNN, rhythm analysis or breathing rate. A ring-only day can have sleep or load information without a valid Charge.
- An oxygen-related signal and an experimental step estimate have additional limits. Neither establishes equivalence with the manufacturer’s app.
- A phone-paired ring can fail to connect on macOS. Avoid resetting a ring to troubleshoot noopU. A reset can lose records. Keep your existing setup if you depend on it.
- Never share a device key. Features that require the manufacturer’s services can remain unavailable. The optional Oura cloud importer requires a separately configured developer build.

Technical notes cover [WHOOP 4.0](PROTOCOL_WHOOP4.md), [WHOOP 5.0](PROTOCOL_WHOOP5.md), [5.0 sensor work](WHOOP5_DEEP_DATA.md) and the [Oura protocol](OURA_PROTOCOL.md). Research notes can describe work that is incomplete or disabled in the public app.

noopU is independent of WHOOP and Oura. See the [disclaimer](../DISCLAIMER.md) and [credits](../ATTRIBUTION.md).
