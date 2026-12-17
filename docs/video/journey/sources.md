# Journey video: where every claim comes from

One line per claim the video makes, with the file or command that shows it. File lines are as of `main` at `d3599b9` (17 December 2026), the commit this branch starts from. Numbers are as of that commit and are not rounded. The scene list (`scenes.json`) names each claim by its id.

To check a line again, run its command from the repository's root, or open the file at the line given. `gh` commands read the public repository `engrmnaveed/macdisplay-16x` and change nothing.

| Id | What the video says | Where it comes from |
|---|---|---|
| studio-trust | "Software is getting cheap to write and expensive to trust." | The studio's own line, on the home page of https://16xbrains.com/, read 18 December 2026 |
| studio-agents | "Agents do the typing. We own the decisions." | The studio's own line, on the home and studio pages of https://16xbrains.com/, read 18 December 2026 |
| product | A free, open source menu bar app for a Mac's external monitors | `README.md:7` "Your external monitors, controlled from the menu bar."; `README.md:20` "Free and open source, by 16X Brains" |
| features | Hardware brightness and volume, keys that reach the monitor, every text size it can show, and the desk arranged in a click | `README.md:8`, word for word except "your desk" → "the desk" |
| stack-swift | Swift 6, Apple silicon | `AGENTS.md:38` "Target Apple silicon and Swift 6 with the Command Line Tools" |
| stack-mit | MIT License | `LICENSE`; `README.md:308` |
| stack-deps | No third-party dependencies | `README.md:262` "A SwiftPM package with no third-party dependencies."; `grep -c '\.package(' Package.swift` prints 0 |
| ai-maintainer | "Display 16X is designed and directed by its maintainer at 16X Brains, who decides what gets built, approves every change before it reaches main, and tests the app in daily use on real monitors." | `README.md:215`, word for word |
| ai-claude | "The code is written by Claude, Anthropic's AI model, working as a coding agent under that direction." | `README.md:215`, word for word. The video says no more and no less about the AI's part than this sentence and the one above it |
| planning | One planning session holds the plan and supervises the work until the product is finished | `docs/roadmap.md:55` "The planning thread keeps these documents and drives the work until the product is finished"; `AGENTS.md:19` |
| milestones | Each milestone is built in its own session, on its own branch, in its own worktree | `AGENTS.md:19`, word for word; the branches: `gh pr list --repo engrmnaveed/macdisplay-16x --state all --limit 200 --json number,headRefName` shows `v0.1-core` (1), `release-mechanism` (3), `v0.2-layout` (5), the interface pass (7), `v0.3-scaling` (10), `v0.4-hdr-color` (15), `skins` (21), `signing/developer-id` (34) |
| milestone-names | The milestones in the diagram: v0.1 Core, Release mechanism, v0.2 Layout, Interface pass, v0.3 Advanced scaling, v0.4 HDR and color, Skins, Developer ID signing | `docs/roadmap.md` section headings under "3. Milestones"; pull requests 1, 3, 5, 7, 10, 15, 21, 34 (command above) |
| bug-sessions | Two standing bug-fix sessions, since 27 November 2026 | `AGENTS.md:21` |
| domain-log | Findings travel upward in a domain log | `AGENTS.md` "Who changes what": "docs/domain-log.md is how build work reports upward" |
| domain-log-count | 70 dated entries | `grep -c '^## [0-9]' docs/domain-log.md` prints 70 |
| domain-log-titles | The four entry titles shown on screen | `docs/domain-log.md`, headings at lines 55, 136, 658 and 766: "macOS replaces a display's DDC service across sleep, and the display keeps its place"; "Homebrew never had Display 16X: four releases passed without reaching the tap"; "No reply is not the same as no control"; "A monitor can report a control it does not have" |
| owner-word | Pushing, pull requests, merging, tagging and publishing each wait for the maintainer's word | `AGENTS.md:24` "Pushing a branch, opening a pull request, merging into main, tagging and publishing each wait for the owner's word." The owner is the maintainer of `README.md:215` |
| rules-file | The rules are written down in one file | `AGENTS.md`, section "Rules" |
| idle-rule | Idle means idle: no timers, no polling | `AGENTS.md:30` "No repeating timers and no polling" |
| idle-measured | Measured on the development Mac over ten minutes: 0.003% of one core | `docs/feasibility.md:462` "0.02 s of CPU in 600 s, which is 0.003%"; the Mac is the M5 Pro of `docs/feasibility.md:458`. Measured again for v0.2: `docs/roadmap.md:220` |
| reversible | Every change to a display can be undone: Keep or Revert, and it goes back by itself after 15 seconds | `AGENTS.md` "Anything that changes the user's displays must be reversible"; `README.md:160` "ask Keep or Revert, and go back by themselves after 15 seconds"; the rendered panel shows "Goes back by itself in 0:15" |
| private | Private macOS interfaces live in one module and are looked up at run time; a missing one turns off one control, never the app | `AGENTS.md:31` "Resolve them at run time and expose each as an optional capability. A missing symbol disables a control. It never prevents launch."; `README.md` table: "Every symbol is looked up at run time, and a missing one turns one control off" |
| private-update | (diagram) A macOS update can turn one feature off; it cannot stop the app from launching | `PRD.md`, principle 4: "They are resolved at run time, so a macOS update can turn a feature off without stopping the app from launching." |
| modules | (diagram) The six modules and what each is | `README.md`, "How the code is put together", the table of targets |
| engine | The menu, the keys and the command line all build a command for one command engine | `AGENTS.md:32`; `README.md` "The menu, the keys and the CLI all build a command and hand it to one command engine." |
| engine-surfaces | (diagram) The surfaces: menu bar panel, brightness and volume keys, global shortcuts, the `display16x` command line, `display16x://` links; and what they change: brightness, contrast and volume, text size and modes, rotation, arrangement, HDR and color | `README.md`, "What it does"; "nothing calls a controller directly" is `AGENTS.md:32` |
| gate | Every automatic write passes one gate, which safe mode keeps closed | `README.md` "Every automatic write passes one gate, which safe mode keeps closed." |
| independent | Written from Apple's documentation, public feature descriptions and openly licensed projects, which are credited | `README.md:308`; `THIRD_PARTY.md` |
| hw-record | Every hardware check records the Mac, the macOS build, the monitor and the connection | `AGENTS.md:47`; every dated heading of `docs/feasibility.md`, for example line 60 "23 November 2026 · v0.1 Core build · Apple M5 Pro (Mac17,9) · macOS 27.2.1 (26B131)" |
| owner-checks | On 23 November, 14 layout checks ran with the maintainer at the desk; the layout was recorded first and matched the record after every one | `docs/roadmap.md:220` "Fourteen of the fifteen owner checks ran on the test desk, and the layout matched its record after every one."; `docs/feasibility.md:628` "(23 November, 12:17 to 13:09, the owner at the desk)" and line 630 "The layout was recorded at 12:17 … and matched that record after every check" |
| owner-bugs | Those checks found two bugs, both fixed on the milestone's branch | `docs/roadmap.md:220` "The checks found two bugs, both fixed on the branch" |
| crash | 24 November: the first build of version 0.4 crashed a second after it started | `docs/domain-log.md:170` "The first v0.4 build crashed a second after starting"; `docs/feasibility.md:1014` "at 12:01:46 on 24 November" |
| crash-why | Every check had passed, because none of them started the app | `docs/domain-log.md:170` "the unit tests, the local checks and CI all passed, because nothing started the packaged app" |
| crash-fixed | Fixed within minutes, before 0.4.0 was tagged | `docs/feasibility.md:1014` "fixed within minutes"; pull request 18, "Fix the crash at start in v0.4, before 0.4.0 is tagged", merged 24 November 08:55 UTC, before the `v0.4.0` tag (`git for-each-ref refs/tags`: 24 November 23:14 +0500) |
| crash-rule | Now every build is started before it ships | `docs/domain-log.md:170` "the smoke test starts the app … The release run does the same with the signed app"; pull request 19; pull request 20 is the proof run on the crashing commit |
| tap | 26 November: Homebrew had never received the app; four releases had passed with only a warning | `docs/domain-log.md:136` and `:139` "for 0.2.0, 0.3.0, 0.4.0 and 0.5.0. It said so in a warning and the run summary, but the step and the run passed"; pull request 25 |
| tap-rule | A release is finished when the guide's install command works on a clean Mac | `docs/domain-log.md:141` "a release is finished when the command the guides give installs it on a clean Mac, not when its run passes" |
| tap-check | Every release run now ends by installing it from the tap on a clean Mac | `README.md:255` "Each release run ends by installing the release from the tap on a Mac that has never had it."; the 0.5.3 release run's last job, `gh run view 46360631589 --repo engrmnaveed/macdisplay-16x --json jobs`: "Install from the tap / brew install --cask engrmnaveed/tap/display16x success" |
| stall | 30 November: a test run stalled for ten minutes, with 17 tests unfinished | Pull request 33's description: "ran into the step's ten minute limit. Seventeen tests had started and never ended." (`gh pr view 33 --repo engrmnaveed/macdisplay-16x`); `CHANGELOG.md:8` "held the CI run of 30 November for ten minutes" |
| stall-proven | One cause was proven, by a test that forces it | Pull request 33: "The one stuck test that is explained" and "WaitTests holds the crash test … On the old helpers it never ends."; `CHANGELOG.md:8` "`WaitTests` forces it" |
| stall-open | For the other 16, the fix says plainly: not explained | Pull request 33, "What is still open": "Sixteen of the seventeen tests are not explained." |
| stall-report | A stalled run now reports where it is stuck | `CHANGELOG.md:9` "A unit test run that stalls now explains itself"; `scripts/unit-tests.sh` |
| first-commit | First commit on 22 November 2026 | `git log --reverse --format='%h %ad' --date=iso \| head -1` prints `ac04005 2026-11-22 22:24:… +0500` |
| releases | Seven releases, from 0.2.0 on 23 November to 0.5.3 on 30 November | `gh release list --repo engrmnaveed/macdisplay-16x` lists 7, v0.2.0 to v0.5.3; tag dates from `git for-each-ref refs/tags --format='%(refname:short) %(taggerdate:iso)'`: v0.2.0 23 Nov, v0.3.0 24 Nov, v0.4.0 24 Nov, v0.5.0 25 Nov, v0.5.1 27 Nov, v0.5.2 27 Nov, v0.5.3 30 Nov (all +0500) |
| v01-done | v0.1 Core done on 23 November | `docs/roadmap.md` "v0.1 Core": "The owner called v0.1 Core complete on 23 November 2026"; pull request 1 merged 23 November 06:01 UTC |
| stall-fix-date | The stalled-run fix merged on 3 December | Pull request 33 merged 2026-12-03 07:24 UTC (`gh pr list --state all`) |
| signing-date | Developer ID signing merged on 17 December | Pull request 34 merged 2026-12-17 18:43 UTC; `docs/domain-log.md:9` |
| commits | 265 commits | `git rev-list --count d3599b9` prints 265 (218 without merges) |
| prs | 34 pull requests | `gh pr list --repo engrmnaveed/macdisplay-16x --state all --limit 200 --json number --jq length` prints 34 (33 merged; 20 was a proof run, closed by design) |
| tests | 594 tests | `swift test list \| wc -l` at `d3599b9` prints 594, all distinct; pull request 33: "594 tests pass locally" |
| ci | Every pull request runs the unit tests on CI | `.github/workflows/ci.yml` runs on `pull_request`; `README.md` "Checks that run on every pull request" lists `swift test` |
| next | Next: 0.5.4, the first release to be signed with a Developer ID and notarized by Apple | `docs/domain-log.md:11` "the first signed release is 0.5.4"; `CHANGELOG.md` "Unreleased" |
| app-pictures | Every picture of the app | Rendered by `scripts/render-surfaces.sh` from made-up monitors in the test process, never a screen recording |
