# Workflow

Use the engineering rules in the app’s `AGENTS.md` and `docs/CONTRIBUTING.md`. Run commands
from `~/Developer/noop/app`. Its `dist/` link points to the handbook checkout at `../handbook`.
The public name is **noopU**. Local paths, schemes, preference keys and app identities
retain their established names.

## 1. Privacy: what stays on the owner's Mac

The `main` and `handbook` branches are public. The owner's personal data never goes into either, in any commit.

- **Private** means anything about Utku as a person: his strap logs, backups and developer files; heart rate, HRV,
  sleep stages or any reading from the owner's nights and days, with or without times; device and phone-usage
  figures (MetricKit, battery); where he is (time zone, places); age, body or health details; his messages quoted
  beyond the project decision they record.
- **Where it lives:** `~/Developer/noop/noop-private-utku/` (outside every repository). The handbook reaches it as
  `handbook/private` (a link, ignored by git), so the tools' inbox and event log (`dist/private/lab-inbox/`,
  `dist/private/events.log`) land there. Its `README.md` lists what is inside.
- **The owner allows the working agent to read and use it** to develop and check NOOP (27 Nov 2026): his real
  nights are the best evidence there is. Use it locally; publish only conclusions that contain none of it, worded as
  "checked on the owner's nights (private)", never his numbers.
- **Before every push**, run `bash dist/tools/privacy-check.sh` (it scans the handbook and the app's tracked
  docs for the usual leaks: figures from the owner's nights, a phone model, MetricKit figures, places, e-mail
  addresses). Fix every hit or
  explain why it is not personal. Commits use the GitHub noreply address already set in `git config user.email`.
- Public PSG datasets (PhysioNet sleep-accel) are not private; a restricted one (DREAMT) is used locally and only
  its aggregates are published.

## 2. Verification

`bash dist/tools/verify.sh` runs the whole loop, cheapest first, and names each log: package tests (WhoopStore,
StrandAnalytics, StrandImport), doc-comment lint, the i18n gate against `origin/main`, parity ledger, parity ratchet,
parity governance tests (on a clean checkout of HEAD), `xcodegen`, macOS tests, iOS build. `--quick` skips the Xcode
app targets. For another worktree: `NOOP_REPO=<path> bash dist/tools/verify.sh`. About 25 minutes in full.

- **Commit before `verify.sh`, and run one at a time** (it tests a clean checkout of HEAD; two runs share the build
  cache and the macOS test host). A failing step does not stop the run. Check the result of every step.
- **Finish the local checks before publishing.** For changes to either Apple check-in
  screen, run `bash dist/tools/measurement-review/run.sh` and
  `bash dist/tools/measurement-review/mac-diary.sh`. Verify both routes before the
  first release. For a report upgrade, run `bash dist/tools/demo-upgrade.sh --review`
  after the simulator build. Compare the old and new row digests. Confirm that the
  simulator ZIP parses, the inventory matches, and the diary totals agree.
  `python3.12 -I dist/tools/test_zip_handoff.py` separately checks a one-file
  handoff using a fresh Python interpreter. Use generated fixtures only for
  this test. Use the full reader for a volunteered archive. The local
  preview route is injected into an unshipped copy. The upgrade uses a pinned source for the
  previous app. The new build number comes from the committed project and
  must match both the installed app and its report. When advancing the old
  fixture, update its revision and number together.
- **Tests need no permission clicks.** Use the generated Strand test action and the same
  `BUNDLE_ID_PREFIX=com.noopapp.unittests` override as `verify.sh` for focused local Mac runs.
  The test action selects an empty scene before app startup. Inject synthetic location clients,
  private preferences and test collectors. Never grant, revoke or reset a person's system permissions
  for a test. Treat an unexpected prompt as a defect. The Mac check requires a successful runner,
  a passing full suite and the completion marker.
- **Android is tested on GitHub.** Run `gh workflow run "Android CI" --repo UtkuDenizAltiok/noopU --ref <branch>`
  for changes under `android/`. Require a green result on the actual Kotlin changes. The workflow summary
  reports JVM test counts and analysis method sizes. The testing build separately assembles and checks
  both APKs. Do not install an Android SDK, run an emulator or add remote simulations.
- **A fork can still block runs after the API says enabled.** If dispatch returns 422, compare the
  repository Actions settings and workflow state with the signed-in [Actions page](https://github.com/UtkuDenizAltiok/noopU/actions).
  On 25 Dec the fork acknowledgement on that page was the missing step. Review the workflows before
  re-enabling them. Verify by dispatching Android CI and checking its conclusion. Leave unrelated
  disabled workflows and token permissions alone.
- **Build both Apple targets locally** (`Strand` for macOS, `NOOPiOS` for iOS); nothing else compiles app-target
  Swift before shipping. `xcodegen` rewrites `StrandiOS/Resources/Info.plist`: `git checkout` it afterwards.
- **A new test must be seen to fail:** copy the changed file aside with its sha256, break the rule, run the test,
  watch it go red, restore, `shasum -c`. Tests run inside a copy of NOOP on the Mac: fail, never crash.
- **A failing GitHub run emails the owner.** Announce a run that is meant to fail before starting it.
- **Run the app.** Simulator walks catch layout, copy and reload bugs no test does. `dist/tools/sim-shot.sh
  <name>` takes a screenshot; `xcrun simctl launch "iPhone 18 Pro" com.noopapp.noop --demo-seed` seeds 120 demo days
  (no strap heart rate, so the engine's pass ends at once: values it stores, such as the sleep need or the sleep
  regularity index, cannot be seen there; prove them with tests). More simulator recipes: `features/simple-mode.md`
  → "How to work".
  For a clean run, use `bash dist/tools/demo-walk.sh iPhone-17e light` or
  `bash dist/tools/demo-walk.sh iPhone-SE-3rd-generation dark` after verification. The tool creates a temporary
  simulator, installs the debug build and saves screenshots locally before removing only that simulator.
  It compares two captures of the central screen area and retries when content is blank or still moving.
  Inspect every screen. Stable captures can still show the wrong screen. Time of day can gate the check-in.
  To check the morning sheet in the evening, prefix the demo command with
  `SIMCTL_CHILD_TZ=America/Los_Angeles` if that zone is in the morning. Choose a zone where the
  app sees about 10 or 11 am. This changes the launched process's local time zone for this test only.
  Confirm the sheet actually appeared. The simulator status bar may still show the host time.
  Also check a retained demo store after time away.
  Keep examples synthetic. A simulator cannot establish how the strap syncs or how accurate its readings are.
- **Report faithfully:** a failing step is named with its log; a skipped step is said to be skipped.

### Avoiding duplicate runs

- Check the workflow, revision and attempt that already ran. Look at the
  failed step first. A new run of the same source will reproduce a bad
  fixture or a compiler error. Fix the cause and run the focused case
  before sending another build to GitHub.
- A direct release already compiles both Apple apps. Run the full Mac tests
  before release. Use the separate hosted app check for PRs, a changed
  workflow or a compatibility question. Do not dispatch another copy of
  a check already running for the same inputs.
- Group related fixes into one tested update. If only a note, test or
  workflow changed after app verification, compare the exact file list.
  Run the affected checks on the new revision and keep the original app
  evidence with its real revision. Rebuild for any change to the app,
  packages, build settings or product resources.
- A failed attempt can contain several unassigned jobs. Count distinct
  starts by workflow run, job name and start time. A successful job
  carried forward on a retry can have a different job ID.
  Follow the [bounded retry procedure](#4-public-builds-for-android-macos-and-iphone)
  for a confirmed GitHub capacity problem. Keep the daily check active.

### Calendar checks

When testing whether something has expired, hold the example still and
advance a test clock across the last valid day. Use relative dates for
ordinary temporary exceptions. Give recorded data a reference time if
an assertion depends on its age. Leave at least one live-clock test for
the production fallback. See the [calendar review](audits/calendar-2027-01-01.md)
for the commands and the separate limits of file and device formats.
Run `python3.12 -I dist/tools/calendar-replay.py` after a protocol clock
change. It checks committed code and uses its own temporary build folders.

### Reading compiler and skip reports

Run `python3.12 -I dist/tools/build-diagnostics.py` followed by verification
logs or saved `gh run view --log` output. Review named compiler locations,
linker messages, other warning lines, skipped test names and Gradle task
states. Confirm build success and test totals in the original logs separately.
A cache hit cannot establish a clean compilation. Compare with the latest
uncached build of the same inputs. Keep logs private. Run the
[reader tests](tools/test_build_diagnostics.py) when changing the log parser.

### Reading a strap log

The owner saves it from More → App → Test Centre → Strap log → Save…; it holds personal data: read it from the
private folder, quote only what a finding needs, never commit it. `python3 dist/tools/hr-timeline.py <log>` shows
heart rate, silences, wrist on/off, banner steps and app runs; `python3 dist/tools/strap-log.py <log> runs|taps|
steps` lists app runs, double-taps and Lift Log steps. One log covers about the last day (2 MB cap, #2386). A log
proves what NOOP did and when, never what iOS drew.

For the 449 public measurement controls, run `bash dist/tools/measurement-review/run.sh`.
The suite uses synthetic inputs, the real optimized reader and independent calendar and
numeric checks. See the [methods and limits](audits/measurement-review-2026-12-28.md).

## 3. Parity: Swift and Kotlin byte-identical

Android is an independent reimplementation; analytics and stored data must be byte-identical (app `AGENTS.md`).

- **Oracle, not reading:** compile the Swift side standalone (`swiftc -O twin.swift main.swift`) over thousands of
  generated inputs, print an FNV-1a hash and a few cases, and paste them as the Kotlin test's expected literals; the
  same generator in a Swift test pins the other direction (examples: `SleepWakeRescoringTests`,
  `SleepRegularityIndexTests`). `dist/tools/oracle/` is an older harness to copy.
- **Ledger and ratchet:** `Tools/parity_ledger.py` must report no new finding; a new twin pair needs
  `--refresh-derived --base origin/main`, never a hand edit. Nested functions count as functions: write small
  helpers as closures. Ratchet against `origin/main`. Python 3.12 (`/opt/homebrew/bin/python3.12`) runs these tools.

## 4. Public builds for Android, macOS and iPhone

Use `main` for the shared [testing release](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest).
The manual workflow is still named “Testing build (fork)”. Its release job accepts `main` only.
The app on the phone is **noopU** with bundle identifier `com.noopapp.noop`. Builds predating
the rename may miss an update. Use the [direct installation instructions](https://github.com/UtkuDenizAltiok/noopU/blob/main/docs/INSTALL.md)
with the existing signing account and keep the app installed.

1. Run all of `verify.sh` and require Android CI for Kotlin changes. Review
   `docs/releases/testing.md`. For the iPhone Release package run
   `python3.12 -I dist/tools/isolated-iphone.py` from the app checkout. It builds
   the committed `HEAD` in a temporary source and build directory. It does not see
   uncommitted edits. Compare its printed revision with the intended code. The
   last line is the IPA path. Confirm the embedded `NoopSourceRevision` on
   each published Apple build matches the compilation commit from the release
   notes. Feed updates can advance the rolling tag. Keep the build log in the handbook cache. An ordinary
   development build can embed the Mac account's home path even with valid signatures.
2. Refresh the rolling AltStore entry from the actual prepared package before final verification.
   Run `python3.12 -I dist/tools/testing-source.py "$ipa" YYYY-MM-DD` with the publication date.
   Check the version, release links and instructions in README and the iPhone guide.
   Run `python3.12 Tools/test_presentation.py` against the refreshed feed. Fast-forward
   `main` to the verified commit and push it (never force-push `main`).
3. Run `gh workflow run "Testing build (fork)" --repo UtkuDenizAltiok/noopU --ref main` once.
   The two Apple jobs and both app checks use `macos-26-intel` and
   `Tools/xcodegen-release.sh` for the same verified
   XcodeGen version. Use the official archive and matching digest together.
   The current downloads stay available through compilation. The publish job waits for all three jobs,
   checks the four staged packages plus the template with `Tools/testing-release.py`, updates changed
   downloads in place and verifies the server digests before touching the tag and release notes.
   The first line is machine-readable for update checks. Keep its three platform counters and order.
   Both update readers take the text before the word `Downloads`. In `docs/releases/testing.md`
   give the first paragraph a short, plain summary without links. Keep the details after a
   blank line. The release generator puts the artwork after the download links. Check with
   `(cd Tools && python3.12 -m unittest test_testing_release)`.
   A file replacement is a separate operation for each download. Preserve a verified copy of the
   previous set through the final public check. A failed upload needs inspection of all five files.
   A change of filenames needs a deliberate release migration. Artifacts expire after one day.
   Check one revision quietly with `python3.12 -I dist/tools/check-runs.py HEAD --expect "Testing build (fork)" --wait 95`.
   Add `--attempts` to inspect earlier failures. The tool only reads GitHub. It reports
   state transitions and returns a failure when a required workflow is absent, pending
   at the time limit, cancelled or failed. A read failure never authorizes a retry.
   Swift Packages CI now runs all eight packages and three tools on one Mac. Verify a
   complete list via `bash Tools/check-swift-packages.sh` when the workflow changes.
   If a Mac job never starts, check its empty step list, absent runner and the explicit
   GitHub annotation. Wait for other jobs to finish. Avoid repeated dispatches and
   blind retries. For confirmed capacity failure retry only failed jobs at most once
   in that incident, with `gh run rerun <run-id> --failed --repo UtkuDenizAltiok/noopU`.
   If capacity is still unavailable, check the [fallback](#when-github-actions-cannot-start).
   For an actual test or build failure, diagnose the first failing step and reproduce it locally.
   Reconcile partial uploads before taking any action on publication failures.
4. `bash dist/tools/release-check.sh <main sha> "<a new English string>"`: the release targets that commit, five
   files, the `.ipa` downloads (HTTP 200), and the string's German translation is inside it.
   Also run the five-file check below. Check the AltStore entry against the final uploaded IPA with
   `python3.12 -I dist/tools/testing-source.py "$ipa" YYYY-MM-DD --check`. If packaging changed its size,
   reconcile only the size fields from the actual GitHub artifact, check the feed and commit.
   Run the privacy check, push the metadata change, fast-forward the tag and update the release
   target to match. Keep the executable source commit in the notes. If the reader guides
   need a correction after packaging, use the original source commit as the
   third argument of `Tools/testing-release.py` and pass `--guide-revision` with the full
   corrected guide commit. Verify the first line, source, changed guide links, five downloads,
   filenames and digests before editing the notes. Verify the public feed and repeat the
   five-file and release checks on the final commit before announcing the release.
5. Tell the owner plainly that the build is ready and whether it is **just update** (install over the app with
   AltStore; keeps everything) or **wipe and reinstall** (only for an edited shipped migration or a stored value
   changing meaning; a new migration never needs it). The 27 Nov 13.0.0 install was a deliberate fresh start.

**The phone's signing lasts 7 days** (AltStore with a free Apple ID). AltStore → My Apps → Refresh All renews it,
with AltServer running on the Mac (same Wi-Fi, or a cable); installing a build through AltStore renews NOOP's own.
If it has run out (tapping says the app is "not available"), reinstall AltStore first (AltServer → Install AltStore…
→ the phone, with the same Apple ID), then Refresh All. Nothing is lost while the apps stay installed, and the
strap's history fills the gap. Never delete NOOP or AltStore to fix it, and never use another Apple ID (that installs
a second, empty NOOP beside the first).

### GitHub and private evidence

Use this repository, its handbook and GitHub Releases. Keep Pages off and
point the About link at the [downloads](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest).
The owner hands off the complete developer ZIP once. The agent uses the
[AI review procedure](features/ai-review.md) and original file privately.
Keep generated report previews in temporary test storage. Publish code, public
controls, non-personal tests and engineering findings only.

### Refreshing the gallery

After the simulator build, use `NOOP_GALLERY=1 NOOP_RELEASE_SHOTS=1 bash dist/tools/demo-walk.sh iPhone-17e light`
and then the same command ending in `dark`. Use the English synthetic history, the same
local date in both runs and a status-bar clock consistent with the greeting. The helper
checks page labels locally. Inspect the full-size `native/` images for animated numbers,
overlays, dates and agreement between pages. Recheck the worked examples in README and
`docs/READINGS.md`. Rebuild the two preview images with `bash Tools/render-gallery.sh`.
Keep screenshots of personal data out of all public materials.

### When GitHub Actions cannot start

Back up all five downloads and record the original tag, notes, asset IDs and SHA-256 digests before touching
the rolling release. Check that nobody else is publishing. Build the changed Apple targets locally from the
verified source, following `.github/workflows/fork-testing-build.yml`.

- Use the isolated iPhone build above. It omits Watch from a **copy**, runs
  `Tools/prepare-ios-sideload-app.sh` and packages `Payload/noopU.app` with the widget.
  Verify the IPA against the feed, permissions and test source *before* any uploads.
- Build the Mac Release scheme Strand for generic macOS with `ARCHS="x86_64 arm64" ONLY_ACTIVE_ARCH=NO`.
  Verify both architectures, ad hoc sign the app and use `ditto -c -k --keepParent` for the ZIP.
- Keep existing Android APKs only after comparing their build inputs with the original build commit, including
  the `android/` tree and the workflow's build commands. If Kotlin changed, wait for Android CI. Preserve the
  spreadsheet if it matches the tracked one. Keep unchanged binaries byte for byte.
- Check all five files locally. Recheck the release before replacing only changed assets with
  `gh release upload testing-latest … --clobber`. Advance the rolling tag to verified main by fast-forward.
  Update the release target and notes, with the actual source links and SHA-256 for each file.
  Keep the existing public prerelease and explain any retained builds. Compare remote digests and downloads.

### Five-file check

From `app/`, use a directory containing the five known packages. For a hosted build, use the build outputs
or the authenticated GitHub assets checked against their workflow, commits and digests. A download compared
with another download checks delivery only.

```sh
python3.12 -I dist/tools/public-release.py "$packages" --local-only
python3.12 -I dist/tools/public-release.py "$packages"
```

The second command checks main, the tag, release target and visibility, file list,
sizes, digests and public downloads. It regenerates the title and complete notes from
the packages. If a pinned build precedes the release target, review the difference.
`public-release.py` accepts only the feed, reader guides, changelog summary and
release generator with its tests. An app change needs a matching build. Test the
source and target checks with `python3.12 -I dist/tools/test_release_target.py`.
Both commands check package identities, Apple signatures, the iPhone widget and
feed, Mac build number and architectures,
APK manifests and presence of a signing block, and the spreadsheet. Both scan archive
contents for this machine’s home path. Run those checks on the producing Mac before
uploading a local build. The scan complements review of files, screenshots and
personal details. Its scope excludes paths to unrelated accounts. Exercise it with
`python3.12 -I dist/tools/test_builder_paths.py`. Android CI remains necessary for Android
tests. As an additional iPhone check, run
`python3.12 -I dist/tools/iphone-release-check.py "$source" "$ipa" "$build" "$key"`
from the final main checkout. Use the executable source in the notes, verified file,
phone build and a key with a distinct German translation. Give the
[shared GitHub release](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest) to the owner.

For the renamed project run `python3.12 -I dist/tools/renewal-links.py "$packages"`
after the five-file check. This compares both public feeds, the old download links,
nine reader and release pages, the cover, preview, app icon, six feed
screenshots and linked README screenshots. For a presentation-only update,
run `bash Tools/render-gallery.sh` with the reviewed simulator captures. Keep
the release notes pinned to the original build source. Only the exact guide,
artwork and rendering paths named in `public-release.py` may move with the
rolling release without rebuilding the apps. Verify each binary against its
original build artifact and compare the public download again.
Check new external instructions in a browser or with the publisher as well. A redirect
can return a working page for a different platform. Test the comparison without
network access with `python3.12 -I dist/tools/test_renewal_links.py`.

The branches `testing-stack` and `testing-build` and the tag `fork/ships-template` belong to the old pipeline (up to
27 Nov 2026) and are kept as history; `tools/retired/ship-build.sh` is that pipeline's script.

## 5. Git

- **Branches:** `main` (the product), `handbook` (this handbook), feature branches named for their change. A feature
  branch is verified, then `main` fast-forwards (or merges) to it. The 17 branches of the old pull requests to the
  original repository (`fix/…`, `codex/…`, `ios-…`, `dreamt-psg`) and the earlier feature branches are history:
  their work is in `main`; keep them (deleting a pull request's branch would close that pull request).
- **Worktrees:** the app checkout is `~/Developer/noop/app` (`main`); the handbook is `~/Developer/noop/handbook`.
  For a separate branch, add a worktree under `~/Developer/noop/work/<name>` and remove it when the branch is merged.
- **Before any history rewrite, tag the old tip** `backup/<what>` locally; retired refs go into a bundle in the
  private folder's `backups/`, never onto GitHub. Force-push only with a pinned lease read by `git rev-parse`.
- **Versions:** `MARKETING_VERSION` in `project.yml` and `versionName` in `android/app/build.gradle.kts` change
  together (13.0.0 from 27 Nov); build numbers (`CURRENT_PROJECT_VERSION`, `versionCode`) increase independently.
  The in-app "What's New" comes from `docs/releases/v<version>.md` through `Tools/appchangelog-gen.py` (needs
  PyYAML; a private virtual environment is fine), with the same items in `CHANGELOG.md`.
- **zsh** does not word-split `$VAR` and expands globs: run such commands through `bash -c`. In zsh write
  `"${VAR}:refs/…"`, never `"$VAR:refs/…"` (`:r` is a zsh modifier).

## 6. Conventions and traps

- **Design tokens only** (`StrandPalette`, `StrandFont`, `NoopMetrics`; Android `Palette`/`Metrics`); warnings use
  `statusWarning`. A disabled `.noopPrimary` button does not dim itself: add `.opacity(… disabledOpacity)`.
- **Row structs take no default parameter values**, so a new column is a compile error at every call site.
- **Booleans are `.integer` 0/1**; any `deviceId` table goes in `deviceScopedTables`.
- **`onChange(of:perform:)` stays single-parameter** (the macOS 13 target).
- **Strings:** every new English string gets all nine locales (de/es/fr/pt-PT gate; it/pl/ru/zh ratchet; an English
  echo fails): `dist/tools/xcstrings-add.py` adds, rewords or drops entries without reformatting the catalogue;
  merge catalogue conflicts by key with `dist/tools/xcmerge.py`.
- **Doc comments:** insert a new declaration above a neighbour's doc comment, never between it and its declaration
  (`Tools/doc_comment_lint.py` then reports at the wrong line on purpose).
- **The Mac's time zone can change between sessions:** count whole days on a UTC calendar and pin a summer-time zone
  in any test that differences days.

## 7. Measuring usage

Rule 1: no usage claim without a number, before and after.
- **CPU in the simulator:** `bash dist/tools/usage.sh "<label>" 60 20` (noopU and the render server over the same
  window, plus the footprint). Measure Release over demo data, alternating old and new builds; a still screen is the
  control. A pure computation can be timed directly in a small release-mode benchmark over realistic synthetic input
  (as for the Stress readouts, 27 Nov).
- **On the owner's phone:** iOS's MetricKit report (#2420) is written into the strap log once a day; a normal day's
  log before and after a change is the real measurement. Count radio work (syncs, commands, reconnects) and pushes
  from the log.
- **Instruments** (`xcrun xctrace record --template 'Time Profiler' --attach <pid>`) when a number needs a cause;
  `dist/tools/rescore-profile/` aggregates a profile. For an instrumented simulator
  build, use `bash dist/tools/rescore-profile/build.sh`. It takes a temporary copy of
  committed source and enables `NOOP_PROFILE_RESCORE` for the simulator in that copy
  only. Never apply the instrumentation patch in a shipping checkout. The optional
  runner uses a new temporary simulator and needs an offline SQLite copy supplied in
  `BACKUP_DB` and the printed build name. Keep the database and trace private. Test
  its safeguards with `python3.12 -I dist/tools/rescore-profile/test_run.py`. Routine
  verification needs only the synthetic measurement suite.

## 8. Caches

Keep long build output in `~/Library/Caches/noop-handbook/`. Read the summary first and narrow down
to failed steps. Record evidence and the next safe action before long operations. Keep release backups
and the logs needed to investigate failures. Nothing private belongs in the build cache.

- Avoid concurrent builds and simulator walks. Use a disposable device for a real UI change, wait for
  boot to finish and let the walk remove its own device. Use in-process previews for isolated states.
  Do not remove personal simulators or runtimes.
- After checking the public downloads and finishing simulator work, run
  `python3.12 -I dist/tools/build-space.py` from the app checkout. Review its size and folder list.
  Use `--apply` when idle to remove the listed compiler products. A later build will regenerate them.
  Run the preview again to confirm. The tool leaves dependency checkouts, logs, installers, archives,
  databases and research alone. Report the measured size, which can differ from the free space change.
- The cleaner accepts only the listed Xcode output paths for this workspace and recognized Swift package
  output. Test with `python3.12 -I dist/tools/test_build_space.py` in synthetic directories.

## 9. Maintaining this handbook

- Keep State true at every milestone and at the end of every session; move finished events into History as one
  entry. Rules keep their numbers. Settled science is not rewritten silently.
- `bash dist/tools/checkpoint.sh save "what"` saves locally; `bash dist/tools/backup.sh "what"` commits and pushes,
  folding local checkpoints into one milestone; `bash dist/tools/checkpoint.sh status --net` shows the handbook,
  every worktree, running jobs, recent GitHub runs and the release. After editing either tool, run
  `bash dist/tools/test-checkpoint.sh`.
