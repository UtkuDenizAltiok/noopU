# Working on noopU

This handbook covers **noopU**, the independent continuation of NOOP 13 for iPhone,
Mac and Android. It reads WHOOP 4.0 and 5.0/MG straps over Bluetooth and keeps its
core history on the device. [The current project](https://github.com/UtkuDenizAltiok/noopU)
is maintained by Utku Deniz Altiok.

Development separated on 27 November 2026 from [NOOP 12.0.0](https://github.com/ryanbr/noop).
Preserve the NoopApp copyright, original credits, PolyForm Noncommercial 1.0.0 license
and historical records. Keep the installed app identifiers and the existing download
filenames. Do not sync with the original repository or send work there.

**Read in this order:**
1. The app's [`AGENTS.md`](https://github.com/UtkuDenizAltiok/noopU/blob/main/AGENTS.md) (on `main`): scope,
   architecture, the cross-platform parity contract, build and test commands, hard engineering rules.
2. [State](STATE.md): what is true now, and the one next safe action.
3. [Rules](RULES.md): the owner's standing decisions and the engineering rules (numbered; other pages cite them).
4. [Workflow](WORKFLOW.md): how to verify, keep both platforms identical, build and ship to the owner's phone.
5. [Sessions](SESSIONS.md): ready prompts and the start / finish procedure for a working session.
Then [Backlog](BACKLOG.md) for what to build next, [History](HISTORY.md) for what was done, and `features/` for
the contracts of individual features. [README](README.md) maps every file.

**Three things never to get wrong:** nothing personal of the owner is ever committed here (this branch is
public; private files live outside every repository, see Workflow → Privacy); a measurement or score changes
only with cited evidence and tests on both platforms (Rules 2–3); explain things to the owner in plain words
(he is not a programmer) and end with one to three simple numbered next steps.
