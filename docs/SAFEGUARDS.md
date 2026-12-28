# Shipping noopU

The product is on [main](https://github.com/UtkuDenizAltiok/noopU). Review the [release procedure](https://github.com/UtkuDenizAltiok/noopU/blob/handbook/WORKFLOW.md) and the [app rules](../AGENTS.md) before preparing a build.

1. Set the same marketing version on Apple and Android. Increment the separate build numbers for each rebuilt target. Preserve the existing signing identities, widget group, package names, backups and release filenames.
2. Update the release card and its translations, [release notes](releases/v13.0.0.md), [testing summary](releases/testing.md) and README. Check that package versions and the iPhone source match. Keep real health history out of screenshots, examples and logs.
3. Run `python3.12 Tools/test_presentation.py` to check the published names, builds, links, images and source metadata. Verify the selected commit on Apple and Android. Check both user interfaces where available and document any untested hardware behavior. Review the files and run the privacy checks before pushing.
4. Publish from this repository’s main branch with [Testing build (fork)](../.github/workflows/fork-testing-build.yml). It updates the **testing-latest** release. Its header carries the build numbers used by the apps to check for updates.
5. Download all five assets from the public release. Compare hashes, contents, identities and versions. Verify the iPhone widget, the two Android packages, the Mac executable architectures, the Lift Log template and the [AltStore feed](../altstore-source.json). Confirm the tag, release target and main commit agree. A failed job can leave a partial release.

The maintained version has one publishing destination. Keep credentials in the authorized publishing environment. Never send release assets to another maintainer or mirror. Historical scripts are [archived as text](archive/noop/).
