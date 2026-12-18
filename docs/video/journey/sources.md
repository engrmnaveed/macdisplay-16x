# The studio's pitch: where every claim comes from

One line per claim `pitch.video` makes, with the file or page that shows it. The scene list names each scene's claims by their ids, in a comment. File lines are as of `main` at `d3599b9` (17 December 2026), the commit this branch starts from. The studio's site was read on 18 December 2026.

To check a line again, open the file at the line given.

| Id | What the video says | Where it comes from |
|---|---|---|
| pain | With a good monitor on a Mac, the text is too big at one size, too small at the next, and can turn soft at the size that fits | The owner's own experience and the reason the project was started, in his words, 18 December 2026. Not a measurement, so the voice says "can" |
| drawn | (illustration) The monitor with the same sentence at four sizes | Drawn in `pitch/*.svg` and marked "Illustration". It is not a picture of macOS or of the app, and the coarse letters in `soft.svg` are drawn blocks |
| paid | Good tools for this exist; the ones we liked cost money | The owner's own experience, 18 December 2026, said as "we". No product is named or shown |
| free-open | Display 16X is free and open source | `README.md:20` "Free and open source, by 16X Brains"; `LICENSE` |
| idle | It sits idle until you use it | `README.md:159` "Idle means idle. No timers, no polling. Nothing draws frames unless you switch a feature on."; `docs/feasibility.md:462` "0.02 s of CPU in 600 s, which is 0.003%" |
| sizes | The sharp sizes the monitor has are in the menu bar, one click away | `docs/guide/text-size.md`, "Change the text size": each card in the panel has a text-size strip, and a click on a step changes the display at once. The strip keeps the HiDPI sizes and the panel's native one, in the panel's shape and 720 lines or more, `Sources/DisplayCore/Modes.swift:264`, so the video does not say "every". Checked on both test monitors: `docs/guide/text-size.md:67`. Nothing is said about macOS: `docs/domain-log.md:741` records that the list macOS gives apps leaves some of these sizes out, and that they are the kind System Settings offers, so "macOS leaves them out" could be heard as more than was seen. Adding sizes a display does not offer is left out too: the app's own use of it is only unit-tested (`docs/guide/more-sizes.md`) |
| undo | Not answering puts the old size back after fifteen seconds; what the app changes on your displays can be undone | `docs/guide/text-size.md:26`; `AGENTS.md:36` "Anything that changes the user's displays must be reversible"; seen on hardware, `docs/feasibility.md:285` |
| keys | The Mac's brightness and volume keys reach the monitor | `README.md:56` "Your Mac's brightness and volume keys reach the monitor under the pointer." |
| desk | The screens sit on a desk drawn to scale, and are dragged | `README.md:72` "Drag displays on a desk drawn to scale" |
| people | An AI model writes the code; a person chooses what gets built and approves every change | `README.md:215` "its maintainer …, who decides what gets built, approves every change before it reaches `main`" and "The code is written by Claude, Anthropic's AI model, working as a coding agent under that direction." The description carries both sentences whole |
| rules | The rules are written down, in the open, and kept. Four of them in plain words | `AGENTS.md`, public in the repository: "Idle means idle" (line 30), "Every automatic write passes the automation gate" (34; `README.md:162` "writes nothing, unless you ask it to"), "must be reversible" (36), "Run `swift test` for every change" (42). Kept: the idle rule and the timed revert were both measured (see idle, undo) |
| daily | In daily use on real monitors | `README.md:215` "tests the app in daily use on real monitors" |
| record | We publish what we checked, what we have not tried, and what went wrong | `README.md:145` "What was checked", `:151` "Not tried yet"; `docs/feasibility.md`; faults in public in `docs/domain-log.md:136`, `CHANGELOG.md:8` and pull request 33. The video does not say that everything is checked on hardware before it ships: the README marks some features as unit-tested only |
| outlives | "Software that outlives the model it was built with." | The studio's own line, the first on https://16xbrains.com/ |
| stays | The design, the rules, the checks and the record stay when the model changes | They are files in the repository, whatever model reads them: `docs/core-architecture.md`, `AGENTS.md`, `Tests/` and `scripts/`, `docs/feasibility.md` with `docs/domain-log.md` |
| studio | 16xBrains, 16xbrains.com, "Start a conversation" | The site's spelling of its name and its own call to action |
