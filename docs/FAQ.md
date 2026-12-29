# noopU questions

[Install and update](INSTALL.md) · [Device support](HARDWARE.md) · [Understand scores](READINGS.md) · [Troubleshoot](../SUPPORT.md)

## Is this the NOOP I already have?

noopU continues Utku Deniz Altiok’s **NOOP 13**. It grew out of the original [NOOP 12](https://github.com/ryanbr/noop) and is maintained independently. Another NOOP-based app may have a different database, signing key or settings. Check the release source and keep a private backup before changing apps.

## Why is my old app missing the update?

Older builds expect the previous repository address and release heading. Use the [direct update instructions](INSTALL.md) for the first move to noopU. If the installer offers a second copy, stop and verify the signing account or Android variant. Keep the app that contains your history.

## Does it need an account?

Connecting to a supported strap, storing history and calculating local scores require no noopU account or hosted service. Sideloading on iPhone requires signing. Optional external services can have their own account requirements. noopU cannot provide or activate subscription services offered by a manufacturer.

## Why do I have a live pulse but no sleep or Charge?

Live pulse and historical recording use different paths. Look for a new saved interval, then check the date and available signals on Sleep. Local Charge also needs usable baseline nights. A missing score can mean there’s too little information. See [first sync](INSTALL.md#first-sync) and [firmware limits](HARDWARE.md).

## Why does my resting heart rate differ?

A single low beat, a sustained low period and an average across the night answer different questions. The local sleep analysis can use the lowest sustained five-minute average. Different sleep boundaries, missing periods or an imported figure can also change the result. Compare the same night and definition before interpreting a difference.

## Why does my HRV differ?

Check **RMSSD versus SDNN**, the interval selected for analysis and which beats survived filtering. Similar average heart rates can have different beat-to-beat variability. Incomplete or repeated intervals can make a figure unusable. See the [analytics notes](ANALYTICS.md) and [reading guide](READINGS.md#health).

## Why is the Charge breakdown missing?

An imported score might have no point calculation. For a local score, noopU shows point changes only when it can reproduce the saved result. You can still inspect the readings from that night. A dated older Charge may stay visible while you wait for today’s data.

## Can I correct a sleep?

Use the morning check-in for approximate feedback, including **Not sure**. A manual interval edit changes the displayed sleep period. Some heart measurements and Charge can still refer to the original interval. Read the notice in the editor before saving. Keep a backup before making large changes.

## How does my data leave the device?

Local collection and scoring work offline. Automatic update checks contact GitHub by default. Optional features such as external coaching, an Android self-hosted export or a share action can send data to destinations you choose. System services, installers, cloud backups and synced folders have separate settings. See the [network inventory](PRIVACY_SECURITY.md#11-network-paths-canonical-inventory) and [security policy](../SECURITY.md).

## Can I share just the morning comparison?

On Apple devices, open [Morning check-in](READINGS.md#morning-check-ins) in the Test Centre. After you answer in the current build, choose **Share check-in summary**. The small JSON file contains counts and total errors. **Create full report** includes your health history, backup, journal and logs in an unencrypted ZIP. Keep both files private.

## Is this a medical device?

No. The scores, estimates and alerts are for personal tracking. They cannot diagnose illness or establish that exercise is safe. Seek professional advice for health concerns. Read the [disclaimer](../DISCLAIMER.md).
