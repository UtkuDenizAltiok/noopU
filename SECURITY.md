# Security policy for noopU

## Report privately

Use [Report a vulnerability](https://github.com/UtkuDenizAltiok/noopU/security/advisories/new) on **this repository**. GitHub’s private reporting feature is enabled. [GitHub explains the process](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately).

Describe the affected build and platform, the impact, and a minimal reproduction with **invented data**. Omit health history, device identifiers, credentials, diagnostic archives and private contact details. Please do not post vulnerabilities in public issues or pull requests. If the private form is unavailable, hold sensitive details until a private channel is available.

This project is independently maintained. There is no guaranteed response time. Fixes target the [current testing release](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest) and the current source on main.

## Scope

Reports are useful for problems with Bluetooth input handling, local storage, import and backup files, widgets, diagnostics, permissions, release integrity, or data leaving the device without a corresponding action or setting. Third-party services and strap firmware are maintained separately.

See the [privacy and network inventory](docs/PRIVACY_SECURITY.md) for boundaries and defaults. Automatic update checks contact GitHub. Core sensing and scoring stay local. The published iPhone IPA must be signed by the installer. The Mac ZIP is ad hoc signed and unnotarized. Both Android packages use a public testing key. Verify release files against the checksums on this repository.
