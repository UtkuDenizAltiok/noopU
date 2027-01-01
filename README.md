<img align="left" src="https://raw.githubusercontent.com/UtkuDenizAltiok/noopU/main/StrandiOS/Resources/Assets.xcassets/AppIcon.appiconset/icon_1024.png" width="64" height="64" alt="noopU">

# noopU handbook

[Project](https://github.com/UtkuDenizAltiok/noopU) · [AI review](features/ai-review.md) · [Downloads](https://github.com/UtkuDenizAltiok/noopU/releases/tag/testing-latest) · [Reading guide](https://github.com/UtkuDenizAltiok/noopU/blob/main/docs/READINGS.md)

This public branch records how to maintain noopU, the independent continuation of
NOOP 13. Start with [AGENTS.md](AGENTS.md) and [State](STATE.md). Historical entries
keep the names and build numbers they used at the time.

| Need | Read |
|---|---|
| What is true now, and the next safe action | [State](STATE.md) |
| The owner's decisions and the engineering rules | [Rules](RULES.md) |
| Verifying, parity, builds for the owner's phone, privacy | [Workflow](WORKFLOW.md) |
| Ready prompts and the start / finish procedure | [Sessions](SESSIONS.md) |
| What to build next, with its evidence | [Backlog](BACKLOG.md) |
| What was done, by date | [History](HISTORY.md) |
| Simple mode: design v6, how each step was built, the science table | [Simple mode](features/simple-mode.md), its [diary](features/simple-mode-diary.md) |
| Step counting: how it works, edge cases, the decided next work | [Steps](features/steps.md) |
| Feature contracts | [Lift Log](features/lift-log.md), [Live HR banner](features/live-hr-banner.md), [High heart rate warning](features/high-hr-warning.md), [Developer loop](features/lab.md) |
| Morning guidance, sleep charts, calibration and peer research | [25 December audit](audits/morning-evidence-2026-12-25.md) |
| Seven open projects, steps and widgets | [Comparison](audits/seven-projects-2026-12-25.md) |
| Corrected nights, step days, replacement straps, warnings and updates | [Measurements and release checks](audits/measurement-continuity-2026-12-25.md) |
| Connection, history, battery and late sensor readings | [Sync and battery review](audits/sync-and-battery-2026-12-25.md) |
| Workout timing, gaps in HRV, widget dates and first launch | [Overnight and exercise review](audits/overnight-evidence-2026-12-27.md) |
| Readiness by date, Simple Today, Loop0 and sync warnings | [Calendar and guidance review](audits/dated-readiness-2026-12-27.md) |
| noopU name, measurement checks, same-night readings and timing results | [Measurement review](audits/measurement-review-2026-12-28.md) |
| A fresh review from one ZIP, sensor gaps and optical fallback | [ZIP handoff audit](audits/zip-review-2026-12-29.md) |
| Release delays, backup safety, contrast and detailed feedback | [Full review](audits/full-review-2026-12-29.md) |
| Private check-in summary, held-out mornings and HRV runtime | [Morning review](audits/personal-review-2026-12-28.md) |
| LOOPØ 0.12.1, short HRV checks and complete sleep intervals | [Beat timing study](audits/beat-timing-2026-12-28.md) |
| GitHub checks, clock limits and timestamp replay | [Calendar and timestamp review](audits/calendar-2027-01-01.md) |
| Audits with runnable evidence (public and synthetic data) | [`audits/`](audits/) |
| Commands and helpers | [`tools/`](tools/) (`tools/retired/`: kept, no longer used) |

## Engineering and artwork

The [AI review guide](features/ai-review.md) documents the private improvement process.
The [release audit](audits/full-review-2026-12-29.md) contains public engineering results.

The app’s [icon renderer](https://github.com/UtkuDenizAltiok/noopU/blob/main/Tools/render-brand.swift)
defines the mint and navy icons. The [preview layout](https://github.com/UtkuDenizAltiok/noopU/blob/main/marketing/preview.html)
uses the [synthetic phone screens](https://github.com/UtkuDenizAltiok/noopU/tree/main/docs/assets/noopu).
Use [the gallery instructions](WORKFLOW.md#refreshing-the-gallery) when updating them.
The older gold brand generators and archived media are historical references.

## The folders on the owner's Mac

```
~/Developer/noop/                 workspace for noopU (the two Git branches have separate checkouts)
  app/                            the app: clone of UtkuDenizAltiok/noopU, branch main (public)
  app/dist -> ../handbook         a link, so instructions written as dist/... keep working from app/
  handbook/                       this handbook: a git worktree of the same repository, branch handbook (public)
  handbook/private -> ../noop-private-utku    the tools' local log and inbox (ignored by git)
  noop-private-utku/              the owner's private files: never committed, never published
  datasets/                       public research datasets (PhysioNet sleep-accel), re-downloadable
~/Library/Caches/noop-handbook/   build products and logs, rebuildable (Workflow → Caches)
```

Rules for this branch: one subject has one home and other pages link to it; State holds current facts only,
Backlog unbuilt candidates, History finished work; rule numbers never change (a retired rule is marked); nothing
personal of the owner is ever written here (Workflow → Privacy).
