# Changelog

## Unreleased

## 0.5.5

Display 16X can now be installed from a disk image. The app itself is the same as 0.5.4.

### New

- **A disk image,** `display16x-0.5.5-macos-arm64.dmg`, beside the ZIP: open it, drag Display 16X to Applications, and open it from there. The disk image is signed with the Developer ID and notarized by Apple, and so is the app on it. It has its own SHA-256 file and build-provenance attestation. The ZIP and the Homebrew cask stay as they were. The [install guide](docs/install.md#install-from-the-disk-image) has every step.
- **One address for the newest disk image:** https://github.com/engrmnaveed/macdisplay-16x/releases/latest/download/display16x-macos-arm64.dmg always downloads the latest release's. Each release from this one on carries its disk image under that name too, the same file byte for byte.

### Updating

- From 0.5.4: both versions are signed with the same Developer ID, so the Accessibility permission for the brightness and volume keys and Homebrew's approval are meant to stay. This is the first update to show it. If the keys stop working, the [install guide](docs/install.md#allow-the-brightness-and-volume-keys) says what to do.
- **From 0.5.3 or earlier,** which were ad hoc signed, give the Accessibility permission once more: under **System Settings → Privacy & Security → Accessibility**, remove the old Display 16X entry with **−** and add the app again with **+**.

### What was checked

- On an Apple M5 Pro Mac with macOS 27.2.1: a trial disk image, made from a build of 0.5.4 by the same steps as this release's, was accepted by Apple's notary service and had its ticket stapled. It held the app and the link to Applications, and nothing else. Gatekeeper's check (`syspolicy_check`) accepted the app on it, whose executables were still the same as the unsigned build's apart from their signatures. This release's own disk image is made and checked the same way before it is published.
- Not yet seen, because this release is the first to show it: opening a disk image downloaded from the release page and the first launch of the app from it, the address above, and the update from 0.5.4.
- Still not tried under the Developer ID signature, as with 0.5.4: contrast, the volume keys on a monitor, a mode change with its revert, HDR and color, sleep and wake, the administrator prompt, and virtual screens.

### For developers

- Publish copies the disk image to `display16x-macos-arm64.dmg`, only once the image has passed its check (`scripts/release-files copy-image`), and adds the copy to the draft with the cask. The attestation is the versioned image's. Before it publishes, it downloads the draft again and compares it with the files it checked and made (`scripts/release-files compare`). It can be run again after it failed with those two files on the draft already; until now the cask alone was enough to stop a second attempt.
- `scripts/sign-release release` also makes the disk image, from the same stapled app as the ZIP: a plain read-only image (UDZO on APFS) with the app and a link to Applications. It signs the image with the Developer ID, asks before it sends it to Apple as a second submission, staples its ticket, checks it as a download, and stages it on the draft release with the ZIP, after one question for both. `scripts/check-signed-archive --image` answers the image's own questions (intact, signature, Developer ID, timestamp, identifier, ticket, exactly the app and the link at its root) and every question about the app on it, mounted read-only and hidden, and detached again however the check ends. Publish stops when the draft has no image, checks it against GitHub's build, attests the ZIP and the image together, and publishes both. A release with `RELEASE_SIGNING=adhoc` has no image. `syspolicy_check` is now asked only about an app with a Developer ID signature and its ticket. `scripts/sign-release notarize` goes through the disk image too, so its steps are tried on a local build before a tag. `scripts/test-signing` rehearses all of it, with the image's refusals and its detaching.
- Links in the release notes work on the release page. A changelog link is relative to the repository, such as `docs/install.md#…`; `scripts/release-notes` now turns each one into a full link to the file at the release's tag. 0.5.4's notes carried one over as it was, which led to a missing page until the published notes were corrected by hand. CI fails when the notes for the current version hold a relative link, or a link to a file that is not in the repository (`scripts/check-release-notes`).
- `scripts/sign-release release` asks before the download with the build's real size. For 0.5.4 it said 1 MB for a build of about 6 MB, because it took only the first digit of the size when GitHub listed one build. The download was checked against its checksum as before.

## 0.5.4

The first release signed with a Developer ID and notarized by Apple. The app itself is the same as 0.5.3.

### Signing

- Display 16X is now signed with a Developer ID and notarized by Apple, with the ticket attached to the app. Gatekeeper accepts it, so its first launch needs no **Open Anyway** step in Privacy & Security.
- **If you update from 0.5.3 or earlier,** which were ad hoc signed, give the Accessibility permission for the brightness and volume keys once more: under **System Settings → Privacy & Security → Accessibility**, remove the old Display 16X entry with **−** and add the app again with **+**. The [install guide](docs/install.md#allow-the-brightness-and-volume-keys) has the steps.
- Later releases signed with the same Developer ID are meant to keep the Accessibility permission and Homebrew's approval from one version to the next. 0.5.5 will be the first update to show it.
- The app now runs with macOS's hardened runtime, which notarization requires. It asks for no extra permission.

### What was checked

- On an Apple M5 Pro Mac with macOS 27.2.1: a build of 0.5.3, signed with the Developer ID by the same steps as this release, was accepted by Apple's notary service, had the ticket stapled, and was accepted by Gatekeeper's check (`syspolicy_check`), with its executables still the same as the unsigned build's apart from their signatures. This release's own app is signed and checked the same way before it is published.
- Under the hardened runtime, the menu bar app started with its settings, wrote brightness on the built-in display, and took the brightness key.
- The Developer ID signed copy of 0.5.3, with a Lenovo P32p-20 attached, as the app's log shows:
  - it reached the monitor over DDC;
  - the Accessibility permission, given while it ran, took effect without a restart;
  - the brightness up key changed the monitor.

  The developer reports that the monitor's brightness slider worked too.
- Not yet tried under this signature: contrast, the volume keys on a monitor, a mode change with its revert, HDR and color, sleep and wake, the administrator prompt, and virtual screens. That copy was not downloaded, so it shows nothing about the first launch of a downloaded one.
- Not yet seen: what macOS and Homebrew show at the first update from an ad hoc version to this one.

### For developers

- Releases are signed with a Developer ID and notarized on the owner's Mac, no longer in the workflow. The Release run builds the app ad hoc and keeps it; `scripts/sign-release release X.Y.Z` downloads that very build, signs it inside out with the hardened runtime and a secure timestamp, has Apple notarize it, staples the ticket, archives it again and stages it on a draft release; after the one approval, Publish checks it against GitHub's build on a Mac runner and publishes it. The workflow holds no signing secret, prints no designated requirement, and keeps no notary log. `scripts/check-signed-archive` answers yes or no about a signed archive for both, `scripts/check-signing-material` keeps certificates, keys, profiles, the local signing settings and Team IDs out of the repository, and `scripts/test-signing` rehearses all of it in CI, ad hoc. The project certificate and the workflow's own signing are gone, and so is `scripts/notarize-macos.sh`. A repository without a Developer ID releases ad hoc by setting the variable `RELEASE_SIGNING` to `adhoc`. `docs/release.md` is rewritten for this.
- A fake monitor call that comes back late no longer hangs the core's unit tests. Their waits gave such a call a fixed time (three seconds in `eventually`, five milliseconds in `settle`). When it came back later, the test had already moved its hand-held clock, and the work then waited for a clock that nothing moved again. That is how the mode service's crash test held the CI run of 30 November for ten minutes; `WaitTests` forces it. The waits in `Tests/DisplayCoreTests/Support.swift` now count each test's calls in flight instead of time, and a wait still open once nothing is in flight fails the test and moves the clock until the work ends. A healthy run of the core's tests is faster than before. The app is unchanged.
- A unit test run that stalls now explains itself. `scripts/unit-tests.sh` runs `swift test`, and if the run has not ended after five minutes (`STALL_SECONDS`), it lists the tests still open, prints the thread stacks of every test process and fails the step. CI and the release checks use it. A new workflow, "Unit tests, repeated", run by hand only, builds once and runs the tests up to 25 times on the runner, stopping at the first stall.

## 0.5.3

Brightness in nits: the brightness bar now shows about how bright white is on the monitor, from the maker's figures, from what the monitor reports, or from a value you enter. This release also fixes monitors whose brightness, contrast and volume stopped working after the Mac slept, until Display 16X was restarted. Two small fixes come with it. Settings from 0.5.2 carry over, and the two new ones, `nitsMaximum` and `nitsMinimum`, start empty.

### New

- The brightness bar shows an estimate in nits in a small bubble above it, such as "≈ 200 nits", which follows the end of the fill as you drag. The maximum it is based on is a value you enter, else the maker's figure for about 50 well-known models whose data sheets come with the app (Lenovo ThinkVision, Dell, BenQ, ASUS ProArt, HP, LG DualUp), else what the monitor says in its EDID. At the monitor's own 0% the estimate starts from the light at its lowest step, never from 0: a value you enter, else a review's measurement of the model, else a tenth of the maximum. A monitor with none of these shows Add nits, which opens its page at the field for it; the field saves on Return or when you click elsewhere. The figure is an estimate, says so, and says what it is based on. `display16x set nitsMaximum 350 --tag 1` sets it from the command line, and `display16x get brightness` adds the estimate. `display16x set nitsMinimum 40 --tag 1` sets the light at the lowest step the same way, and `none` clears either.

### Fixes

- A monitor's brightness, contrast and volume no longer stop working after the Mac has slept. macOS can replace a display's control channel during sleep while the display stays connected, and Display 16X kept using the old one until it was restarted: every change failed with "the connection reported an error (write failed with 0x10000003)". The app now uses the display's current channel for every command, and takes the new one at once when it finds the old one gone. If no working channel can be found, the message says that Display 16X lost its control channel to that monitor and what to do, starting with trying again, and the code goes to the log.
- A value that could not be sent again no longer counts toward deciding that a monitor ignores a control. When a monitor reported another value after a change, and sending the value again then failed, 0.5.2 counted it as one of the two strikes that make Display 16X stop offering the control, although the value never reached the monitor.
- For the estimate in nits, a monitor whose EDID gives zero for its brightness figures counts as giving none, as the standard intends, so it asks for its nits instead of showing about 50.

### What was checked on hardware

- On an Apple M5 Pro Mac with macOS 27.2.1, a Lenovo P32p-20 on HDMI and an LG SDQHD on USB-C.
- **Nits.** Test programs read first what the Mac knows. The LG's EDID gives a maximum of about 295 nits. The Lenovo says nothing about its brightness anywhere macOS can read, which is why the makers' data sheets came in. Then a test build, run with a settings folder of its own while the developer tried it: the LG showed 300 nits at 100% from LG's data sheet, 56 at its lowest step from a review's measurement, and about 58 at 1%, and the developer confirmed it looks right. The Lenovo showed 350 from Lenovo's data sheet, with an assumed 35 at its lowest step. Both monitors' brightness was put back afterwards.
- **The lost control channel** was seen with 0.5.2 on the developer's desk: after 41 hours and 166 sleeps, every change to the Lenovo failed with 0x10000003 while the LG kept working, and a fresh `display16x probe` read the Lenovo without trouble. That state cannot be made on demand, so the fix has not met it: it is proven by unit tests. A build with the fix read both monitors through the new pairing of displays and channels, and changed both monitors' brightness and set it back.
- The two small fixes are unit-tested only.
- Not yet done: a build with all of these changes as the copy in daily use.

### For developers

- Each display has two new settings, `nitsMaximum` and `nitsMinimum`. The makers' figures are a table in `Sources/DisplayCore/DataSheets.swift`, matched by the EDID's maker code and model name. A model is added by hand, from the maker's own page, with its typical SDR brightness and never its HDR peak.
- Each DDC command now asks the display's channel list for its current channel (`DisplayChannels`, in `Sources/DisplaySystem/Controllers.swift`), and renews it once per command when the old one is gone (`I2CTransport.renewConnection(after:)`). The domain log's entry of 29 November says how macOS replaces a display's DDC service across sleep.
- `spikes/nits-probe.swift` and `spikes/edid-blocks-probe.swift` show what a Mac knows about a display's brightness. Both are read-only.

## 0.5.2

A fix release for 0.5.1. Sliders keep their width and show their number inside, a monitor that keeps its value gets a calm note instead of an error, the last value of a drag is sent again when a monitor loses it, and a new README and user guide are written for people who use the app. Apart from these, the app works as 0.5.1 did, with the same settings.

### Fixes

- Sliders keep their length before, during and after a drag. They take the full width of the card, and the percentage sits inside the slider, readable over both parts. A value sent and not yet confirmed is underlined with dots, with a tooltip, and no longer pushes the slider aside. The slider shows an edge and a grip under the pointer, and grows a little while dragged.
- After a drag, the value is checked with the monitor and sent again if the monitor dropped it, at most twice and within about three seconds. The LG SDQHD drops writes while it is busy, which gave "sent 40, but the display reports 41" and could hide its brightness. If 0.5.1 stopped offering a control that does work, **Check Again** on the display's page offers it again.
- A monitor that keeps its value is no longer reported as an error. "LEN P32p-20 kept its volume at 50%." comes first. The second time, the control is no longer offered and its card says why. Only a monitor that still reports what it reported before the change counts as keeping its value; one that moved part of the way keeps the control.
- A brightness drag no longer stays marked as sent after it took.

### Documentation

- The README is now written for people who use the app: how to install it, what it does, with pictures of the panel in light and dark, which Macs and monitors it has been tried with, and what is good to know. The part for contributors comes last.
- A user guide, `docs/user-guide.md`, by what you want to do: the panel, brightness and volume, text size and resolution, arrangement, scenes and shortcuts, HDR and color, more sizes, skins, settings, the command line, and what to do when something does not work.

### What was checked on hardware

- On an Apple M5 Pro Mac with macOS 27.2.1, a Lenovo P32p-20 on HDMI and an LG SDQHD on USB-C, a test program measured first. A monitor that takes a value reports it at the first read, about a tenth of a second after the write. The LG lost the last write of about one burst of writes in ten, while awake, and then kept a value one to five steps short. The Lenovo lost none in 22 bursts, and reports a volume of 50 that never changes.
- Then two test builds with these fixes, each run with a settings folder of its own while the developer tried them. Thirty drags on the LG, made through the app, sent 60 values to be checked, and all 60 were confirmed, 7 of them only after the value was sent again. On the first build the brightness slider stayed marked as sent after a drag; the second build fixed that, and the developer confirmed it clears. The developer dragged the brightness and volume sliders on both builds and reported no other problem.
- Both monitors' brightness and the Lenovo's volume were put back to their values from before and read back. The LG's volume stayed where the developer set it while trying the slider.
- Not yet seen on hardware: the calm note and the "No volume control" line for the Lenovo's volume, which are unit-tested and drawn by the tests in every skin; how the slider looks under the pointer and while dragged; the slider with Reduce Motion on.
- Not yet done: a build with these fixes as the copy in daily use.

### For developers

- Two of the fixes change how the core verifies a write, in `Sources/DisplayCore/ControlService.swift`. It reads back, sends the same value again when the monitor answers with another one, at most two re-sends and four reads, and counts a write as ignored only when the monitor still reports what it reported before the write. A brightness drag now always sends and checks the value it ends on. The domain log's entry of 27 November says why, and `docs/feasibility.md` has the measurements under "Reading a value back after a write".
- `spikes/ddc-settle-write-probe.swift` made those measurements. It writes to a monitor, moving a value a few steps and putting it back. `scripts/docs-pictures.sh` makes the README's and the guide's pictures from the tests' renders of made-up monitors.

## 0.5.1

A fix release for 0.5.0. The brightness and volume keys reach your monitors again, the settings window no longer cuts off its tabs, a display's text-size strip shows the size of a step before you choose it, and `brew install` now installs Display 16X. Apart from these, the app works as 0.5.0 did, with the same settings.

### Fixes

- The brightness keys change the display under the pointer again, and the volume keys reach a monitor that plays the sound. From 0.2.0 to 0.5.0 the app lost track of the display under the pointer right after it started, so both kinds of key went on to macOS and did nothing on a monitor. `display16x --pointer` and `--focused`, and links naming those displays, found no display for the same reason.
- `display16x status`, and the line under the brightness keys switch in Settings → General, say whether the keys are heard, and why a key was passed on to macOS or did not change a display. The log notes when the keys start to end differently.
- The settings window no longer cuts off its tabs and its pages after the first click. The tabs share the width of the window, so they are always shown whole. They are drawn in the skin's colors now, with the chosen tab in the accent.
- On a display's card, the text-size strip shows the size a step gives while the pointer is on it, in the line under the strip, and each step has a tooltip with that size.

### Homebrew

- `brew install --cask engrmnaveed/tap/display16x` now installs Display 16X. Until 26 November 2026 it said the cask does not exist: no release from 0.2.0 to 0.5.0 had reached the Homebrew tap. 0.5.0's cask was added to the tap by hand that day, and 0.5.1 is the first release whose own run puts its cask there. If Homebrew still says the cask does not exist, run `brew update` and try again.
- A release is no longer published when it cannot update the tap, and before a release run finishes it installs the new version from the tap on a Mac that has never had Display 16X, then removes it again.

### What was checked on hardware

- On an Apple M5 Pro Mac with macOS 27.2.1, a Lenovo P32p-20 on HDMI and an LG SDQHD on USB-C, a build with these fixes ran with a settings folder of its own while the developer tried it. The brightness keys changed the monitor under the pointer, first the Lenovo and then the LG as the pointer moved to it, and `display16x --pointer` and `--focused` found the monitor. The developer confirmed the keys work. Both monitors' brightness was read first and put back afterwards. A build without the fix, on the same desk, passed a brightness key on to macOS with the pointer on a monitor.
- On that build the developer also clicked through the settings tabs and moved the pointer over the text-size steps, and saw no problem. Neither leaves a line in the log, so there is no other record of it.
- The volume keys were not tried after the fix. They are unit-tested, and before the fix a volume key was seen passed on to macOS.
- Homebrew: on 26 November, 0.5.0's cask, added to the tap by hand, was installed from the tap on a clean GitHub runner, and the app and the `display16x` command it linked both said 0.5.0. The 0.5.1 release run does the same with its own cask before it finishes.
- Not yet done: a build with these fixes as the copy in daily use.

## 0.5.0

Skins: choose the colors Display 16X is drawn in, from six ready-made skins or two colors of your own. A skin changes how the app looks and nothing on your displays. Studio stays the default, so until you choose another skin the app looks as 0.4.0 did, apart from a settings window made wider for its new tab.

### Skins

- Choose how Display 16X looks in **Settings → Appearance**: six ready-made skins, Studio (the default, as before), System (the accent color chosen in System Settings), Graphite, Ember, Orchid and Moss, or **Custom** with an accent and a color for the surfaces of your own. Every skin follows light and dark mode and Increase Contrast. A choice shows at once on the panel, a display's page, Arrange, the settings window, the Keep windows, the indicator and the notices, with no restart.
- Custom colors stay readable: text and controls are worked out from your two colors in every look, and the accent is drawn lighter or darker only when it has to be, which the Appearance tab says. `display16x get skin` gives the accent as drawn.
- The menu bar icon keeps the system's color in every skin.
- From the command line: `display16x skin` shows the skin in use and every skin there is, `display16x skin ember` wears one, and `display16x skin custom accent=#D6336C surfaces=#E8D8C4` sets your own. `display16x set skin …` works too, and so do links where they are switched on. `display16x help skin` explains the values.
- The choice is part of the settings file, so settings export, import and reset carry it. An older version of the app shows Studio, and forgets the choice the next time it saves its settings.
- The settings window is 80 points wider, so its seven tabs fit.

### What was checked on hardware

- On an Apple M5 Pro Mac with macOS 27.2.1, a build with the skins has been the developer's copy in daily use since 24 November, in Studio.
- Not yet done in the running app: choosing another skin or Custom, and the System skin following a change of the Mac's accent color. Both are unit-tested. The tests measure the contrast of every pair of colors in Studio, every ready-made skin, every accent color macOS offers, awkward custom colors and two thousand random ones, in light, dark and both increased-contrast looks. An off-screen run opens the panel, a display's page, Arrange, the Appearance tab, a Keep window, the indicator and a notice, changes the skin, and checks that each one takes it at once.

### For developers

- A ready-made skin is one line in `Theme.skins`, in `Sources/Display16XApp/Design/Theme.swift`, and the tests measure its contrast on their own. The README's section on the look says how to check one by eye.

## 0.4.0

HDR and color: switch HDR on the displays that have it, choose color profiles with one to fall back to and one for HDR, see how each display's link carries the picture, and keep Night Shift out of the way in HDR. Every feature here is off until you turn it on, in Settings under Advanced or with `display16x set hdrControls on`, `profileControls on`, `nightShiftInHDR on` and `upscaling on`, and each says what it costs next to its switch. Until then Display 16X does what 0.3.0 did. The app has not yet used any of these features on a real display: they are unit-tested, and what test programs proved on hardware is listed below.

### HDR

- Switch HDR from a display's page or with `display16x hdr on --tag 2`, through the same switch System Settings uses. From the panel, and from the command line with `--try`, a small window asks Keep or Revert and switches back on its own when nobody answers. A switch still waiting when the app quits is undone, and one a crash left is undone at the next start.
- `display16x hdr headroom --tag 2` says how far above SDR white the display can show, now and at most, and what sets the level of ordinary windows in HDR.
- Protect HDR: the app puts it back after a wake, a reconnect and a change made elsewhere, and stops after three tries in two minutes, saying so.
- Night Shift and True Tone can go off while a display shows HDR, and come back on afterwards. Only what was on is turned off, only what the app turned off is turned back on, and it is given back when the app quits or, after a crash, when it starts again.
- A display that shows HDR at all times, such as a MacBook Pro's built-in XDR panel, reads as HDR always on, with how far above SDR white it can go. There is nothing to switch, and the app does not offer a switch.
- Hardware brightness in HDR is a switch per display. Turned off, brightness leaves a monitor's backlight alone while HDR is on and says why.
- A virtual screen can offer HDR modes next to its SDR ones, or only HDR: `display16x virtual create Studio 2560x1440 hdr=on connect`.

### Color profiles and presets

- Choose a display's color profile from its page or with `display16x color profile "Display P3" --tag 2`, or give it back its own with `factory`. From the panel it asks Keep or Revert. `display16x color profiles` lists every display profile installed.
- Choose a profile for HDR as well, and it goes on when HDR switches on and comes off when it switches off, whoever switched it.
- Name profiles to fall back to when the chosen one goes missing; the monitor's own comes last. Protect the profile and the app puts it back, through the fallback if it must.
- While a profile of your own is assigned, software dimming pauses on every display, and the panel says so.
- Reference presets of Apple's own displays can be chosen by name. Only the real ones are listed: the built-in XDR panel shows its eleven, without the forty empty slots macOS keeps for custom presets.

### The link

- `display16x color modes --tag 2` lists the ways the link can carry the picture, by depth, encoding, range and transfer, in macOS's own order. `display16x color rates --tag 1` lists refresh rates the link offers that macOS leaves out of the mode list, such as 24 and 25 Hz at 4K. `display16x color dithering --tag 1` says whether the GPU dithers. **On macOS 27 all three are read-only:** macOS offers no documented way to choose a link color mode, a rate outside the mode list, or dithering, so the app shows them and does not change them.
- `display16x probe --color` adds HDR and color to the hardware report, without sending anything to a monitor.

### Brightness above SDR white

- With HDR on, a display could go brighter than SDR white, from its page, with `display16x set upscale 50% --tag 2`, or with the brightness keys past 100%, which stop at 100% first. It has limits per display and never survives a sleep, a lock or the app. **This software upscaling is not active yet and brightens nothing:** the app's color pipeline cannot write a value above white, and the panel and the command line say so until it can.

### Not included

- Direct XDR upscaling, which would drive a built-in XDR panel's own brightness above white. No XDR panel was in use while this release was built, and for a built-in display the app says it is not built yet.
- Choosing a link color mode, a rate outside the mode list, or dithering, as above.

### What was checked on hardware

On an Apple M5 Pro Mac with macOS 27.2.1, an LG SDQHD on USB-C and a Lenovo P32p-20 on HDMI, with small test programs and the hardware report, not yet through the app:

- HDR switched on and off on the LG through System Settings' own switch. The display went dark for a moment and did not leave the system, its mode stayed, and its color table stayed as it was. Its headroom went from 1 to 2.95 potential, which is its 295 nits over 100. Ordinary windows looked paler in HDR.
- A color profile assigned to the LG took effect at once, and giving the monitor's own back removed it cleanly.
- Night Shift was switched on and off.
- The link's color modes, the rates the mode list leaves out, dithering and Night Shift's state read the same through the app's own code as through the test programs.
- Through the app, with the MacBook's lid open: its built-in XDR panel read as HDR always on, up to 16 times SDR white, with its eleven reference presets and its own color profile.

Unit-tested only: everything the app does on its own with these features, protection of HDR and profiles, the profile for HDR, Night Shift off in HDR, reference presets, virtual screens with HDR, and brightness above white.

## 0.3.0

Advanced scaling: sizes macOS does not offer, screens that exist only in the Mac, and HiDPI for a panel that has none of its own. Every feature in this release is off until you turn it on, in Settings under Advanced or with `display16x set overridesEnabled on`, `virtualScreens on` and `mirrorHiDPI on`, and each says what it costs next to its switch. Until then Display 16X does what 0.2.0 did. The app has not yet used any of these features on a real display: they are unit-tested, and what was proven on hardware is listed below.

### More sizes through display overrides

- Add sizes macOS does not offer, for any model of display: fine HiDPI steps across the panel's range (`display16x override flexible --tag 2`), sizes of your own at either density (`display16x override add 2592x2304 --tag 2`), and the panel size, the size macOS picks first, the name macOS shows and whether the display counts as a television. Sizes are typed as the display shows them, turned or not.
- Nothing is written until you have seen it. The preview names every display the file reaches (an override is for a model, so every unit of it), every step, and the file byte for byte. Writing asks for your administrator password in macOS's own dialog.
- Display 16X then reconnects the display so macOS reads the file, and reads back which sizes macOS offers: macOS 27 leaves out some sizes without saying so, and the app tells you which. The main display is not reconnected by the app; replug its cable or log out.
- Remove one override, undo the last change to one, or remove every one the app wrote, from the panel or with `display16x override delete all`. That works while the app is not running too, after a crash for example: every file the app writes carries a marker, so it finds its files from the files themselves. A full reset can also move macOS's saved display arrangements aside, from where `display16x override put-back` restores them. Removing the app leaves overrides and virtual screens' color profiles in place, so remove them first, as the installation guide describes.

### Virtual screens

- Make screens that exist only in the Mac, for headless and remote use: `display16x virtual create Studio 16:9 2560x1440 hidpi @60 connect`. Sizes are generated from an aspect, a step and a limit, or listed by hand, at refresh rates up to 240 Hz, up to the window server's limit of 16384 pixels a side. A screen can copy the shape of a connected display, stand in portrait, and report its own name, serial number and size.
- Connect, disconnect, reconnect or discard one screen or all of them. A disconnected screen keeps its definition. Discarding also removes the color profile macOS made for it.
- Saved screens come back when the app starts and after a wake. A screen linked to a display connects and disconnects with it, and can turn with it. Automatic connects stop after three in two minutes and say so. macOS moves your displays aside when a screen appears; the app puts them back.
- A virtual screen is never counted as a physical display, so the last real display in use is never taken out because a virtual one is there.

### Mirror-based HiDPI

- For a panel macOS gives no HiDPI size of its own, a matched HiDPI virtual screen can be shown on it: `display16x virtual create "LG HiDPI" match mirror=on connect --tag 2`. This keeps the GPU busy with a copy of the whole screen at every refresh, so it has its own switch, starts only for a screen you linked this way, ends when the switch is turned off, and `display16x status` says while it runs.

### What was checked on hardware

On an Apple M5 Pro Mac with macOS 27.2.1 and an LG SDQHD, with small test programs and not yet through the app:

- macOS reads an override file in `/Library/Displays` when the display connects, and not before. Taking the display out of use for a few seconds and back, the way the app reconnects it, is enough.
- Removing the file and reconnecting brings back exactly the sizes the display offered before: 42, with nothing new and nothing gone.
- macOS took some of the sizes the file asked for and left others out without saying why, among them the LG's full panel size as HiDPI. That is why the app reads the list back after writing.
- A virtual screen was created and released while the program kept running. It was gone within 3 seconds, and the displays went back to where they were.

Unit-tested only, and not yet run from the app on hardware: the app's own override write with its preview, its removal from the panel and from the command line, an override for the main display (a cable replug or a logout to make macOS read it was not tried), virtual screens made by the app, across sleep and when the app starts, mirror-based HiDPI, and the override settings other than sizes: the panel size, the size macOS picks first, the name and the television flag.

## 0.2.0

The first published release of Display 16X. It brings display layout and a redesigned interface, and it includes everything in 0.1.0 below, which was not published on its own. It needs an Apple silicon Mac with macOS 14 or later.

### Arrange your displays

- Make a display the main one, drag it on a picture of your desk drawn to scale, or put it next to another without the pointer (`display16x set placement left:end --tag 2 --of-tag 1`). Mirror one display onto another, and stop again. Each change asks **Keep** or **Revert** and goes back on its own after 15 seconds, and `display16x revert` puts the last layout change back.
- Take a display out of use without unplugging it, and bring it back, from the panel or with `display16x disconnect --tag 2` and `display16x reconnect --all`. The last display in use is never taken out unless you allow it. A disconnect lasts until you log out at most. The app reconnects what it disconnected when it quits, at its next start if it stopped unexpectedly, and at once if the last display in use goes away.
- Optionally turn the built-in panel off while an external display is attached, with displays you can exclude. It does nothing while the lid is closed. Off by default.
- Protection, off by default: save a layout and have it put back after sleep, after a reconnect and after a change made elsewhere, and keep a display's resolution or rotation the same way. It waits until displays have stopped coming and going, gives up after three attempts in two minutes, and says on screen what it did. After you keep an arrangement change, the app offers once to protect it.
- Scenes save the current sizes, rotation and arrangement, and brightness if you like, under a name. Apply one from the top of the panel, from the command line (`display16x preset apply Desk`) or with a keyboard shortcut.
- Global keyboard shortcuts for any command, recorded in the settings window or added with `display16x shortcut add ctrl+opt+1 set preset Desk`. They need no Accessibility permission, and a clash with your other shortcuts or with macOS's is pointed out.

### A new interface

- The panel has the app's own look, in navy and aqua. Each display is drawn to scale next to its name, brightness and volume are thick bars with the number beside them, and the text-size strip marks the default size with a dot.
- Each display has a page of its own, one level down: refresh rate, rotation, contrast, where its brightness comes from, what it does not offer and why, its place on the desk, and its options. The panel keeps its size and scrolls on a small screen.
- **Keep** or **Revert** says what changed ("Keep 2560 × 1440?"), what it goes back to and how long is left.
- A value says how it is known: read back from the display, only sent, as with software dimming, or not known yet, as just after a wake. A card says how the display is connected (HDMI, USB-C, Thunderbolt or built-in, named after the Mac's own port) and its size in inches.
- A settings window holds what applies to the whole app: opening at login, the keys, software dimming, scenes, shortcuts, the command line and links, the settings file, and About.
- What needs you comes first: a missing Accessibility permission with its steps, safe mode, a change that failed. The menu bar icon shows a dot when something waits for you, and is drawn dashed in safe mode.
- The on-screen indicator names the display a key reached. The app has an icon.

### Command line and settings

- Resolution by name (`default`, `native`, `previous`, `largest`, `smallest`), favourite modes, size steps along the text-size strip, and rotation in steps or as a toggle. Repeated size steps are gathered into one change.
- The brightness and volume keys reach every display that mirrors the one they target.
- Help for every feature (`display16x help placement`), `min` and `max` as values, a `perform` verb, JSON listings of a display's modes, inputs and identifiers, and raw DDC reads and writes (`display16x get vcp 0x10 --tag 1`; a write needs `--confirm`). A switch turns command line access off.
- `display16x list` and `display16x probe` say how each display is attached, and `get` says whether a value was read back from the monitor or only sent.
- `display16x://` links run commands, behind a switch of their own that is off by default and a token shown in the app, with x-callback-url callbacks.
- Export, import and reset all settings, in the settings window or with `display16x settings export`, `import` and `reset`. A scene or shortcut this version cannot read, for example one saved by a newer version, is left out and logged, and the rest of your settings are kept.

### What was checked on hardware

On an Apple M5 Pro Mac with macOS 27.2.1, a Lenovo P32p-20 and an LG SDQHD:

- Fourteen of the fifteen layout checks: arranging, the main display, placement, mirroring, disconnect and reconnect, from the command line and from the panel with **Keep** and **Revert**; reconnecting at quit; a scene from a shortcut; a layout put back after it was changed in System Settings; and the built-in panel turned off when the lid opens. They ran with the panel as it was before the redesign.
- The redesigned app, in daily use on that Mac since the evening of 23 November. It read both monitors at start and wrote nothing. The panel opened in 76 to 109 ms, the app used about 53 MB with the panel closed, and 0.03% of one core over ten idle minutes.

Not yet tried on hardware: a saved layout across a long display sleep with protection on, the built-in panel coming back when the last external display goes away, the offer to protect a kept arrangement, links, the brightness keys across a mirror set, and the redesigned panel's layout controls one by one. VoiceOver, full keyboard access, Increase Contrast, Reduce Motion and Reduce Transparency were checked in drawings of the interface, not with those settings switched on. What 0.1.0 lists below as not yet run still applies.

### Not included

Shortcuts app actions, which cannot be built with the Command Line Tools alone, and asking macOS to look for displays again.

### For developers

`scripts/render-surfaces.sh` draws every surface from made-up monitors without starting the app, and replaces the app's `--snapshot-panel` option. The look lives in `Design/Theme.swift` and `Design/Primitives.swift`. `DISPLAY16X_SUPPORT_DIRECTORY` gives a build its own settings folder and command socket, and such a build does not start while the normal copy runs. A release is prepared with `scripts/prepare-release` and tagged with `scripts/tag-release`.

## 0.1.0

The first version of Display 16X, a menu bar utility for the display controls macOS leaves out. It needs an Apple silicon Mac with macOS 14 or later. It was not published as a release on its own: 0.2.0 is the first release, and includes all of it.

- One card per display in the menu bar panel, with brightness, text size, refresh rate and rotation, and volume and input where the monitor supports them. The panel's content is built when it opens and released when it closes, and the app does nothing while nothing happens: no timers and no polling.
- Every resolution and HiDPI mode, including the scaled sizes macOS leaves out of its public mode list. Pick a size from the text-size strip, then **Keep** or **Revert**. A change left unanswered goes back on its own after 15 seconds. Rotation uses the same countdown.
- Hardware brightness, contrast, volume, mute and input on external monitors over DDC, with one queue per display so the latest value wins. Brightness is verified on a Lenovo P32p-20 and an LG SDQHD. Input switching has not been run on hardware yet.
- Native brightness for built-in and Apple displays. Built, and not yet tested on such a display.
- Software dimming through color tables, darker than a monitor's own minimum. It is off by default. Dimming left very dark is lifted to a readable level when the app starts and when you come back after the displays were off or the screen was locked for 30 minutes or more.
- Brightness and volume keys that work on a monitor that is not Apple's, with an on-screen indicator. They need the Accessibility permission, and the panel opens the right page in System Settings.
- At start, after wake and when a display comes back, the app reads each monitor and follows it, and writes nothing. For a monitor that forgets its values while asleep, switch on **Put my values back after sleep** in that display's details, or run `display16x set restoreAfterWake on`.
- Settings follow each monitor across restarts, sleeps, cable replugs and port changes, keyed by a tag the app assigns.
- Safe mode: hold Shift while the app starts, or pass `--safe`, and nothing is restored or reapplied automatically.
- Launch at login. Built, and not yet verified.
- The `display16x` command line tool, inside the app and linked by the Homebrew cask. `display16x probe` prints a read-only hardware report without the app, and is the thing to attach to a bug report. `get`, `set`, `step`, `toggle`, `keep` and `revert` go to the running app over a socket only your user can open, and each display's line says `confirmed`, `accepted` or `failed`.
- Settings are one JSON file in `~/Library/Application Support/com.16xbrains.macdisplay16x/`. Nothing leaves your Mac: there are no accounts and no telemetry.
- Each version tag publishes a GitHub Release with `display16x-X.Y.Z-macos-arm64.zip`, its SHA-256 file and a build-provenance attestation, and updates the `display16x` cask in the `engrmnaveed/tap` Homebrew tap. `docs/install.md` in the repository covers both ways to install.

Not yet run on hardware: a MacBook Air M1 with its built-in panel, an Apple display, a monitor that forgets its values in standby, a connection that carries video without DDC, two units of one model, and software dimming with a custom color profile or Night Shift.
