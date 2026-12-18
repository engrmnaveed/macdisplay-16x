# Install Display 16X

Display 16X needs an Apple silicon Mac with macOS 14 or later. Each release on the [releases page](https://github.com/engrmnaveed/macdisplay-16x/releases) has the menu bar app, with the `display16x` command line tool inside it, in a ZIP and, from 0.5.5, on a disk image. Install it with Homebrew, from the disk image, or from the ZIP.

How a release is signed decides what you do when you install it and when you update it. The release notes of each version say how it is signed.

**From 0.5.4, releases are signed with a Developer ID and notarized by Apple.** Apple checks each one before it is published, and the ticket that says so is attached to the app, so macOS opens it without the **Open Anyway** step that earlier versions needed. The brightness and volume keys need the Accessibility permission once, as described [below](#allow-the-brightness-and-volume-keys).

**Releases up to 0.5.3 were ad hoc signed** and not notarized. If you use one of them, the update to 0.5.4 or later asks one thing of you: give the Accessibility permission once more, because the signature it belongs to changes.

## Install with Homebrew

The cask lives in the project's tap, [engrmnaveed/homebrew-tap](https://github.com/engrmnaveed/homebrew-tap). Install it by its full name:

```sh
brew install --cask engrmnaveed/tap/display16x
```

Since Homebrew 6, Homebrew only loads casks from taps you trust, and installing by the full name trusts this one cask. To use the short name in later commands, trust the cask once:

```sh
brew trust --cask engrmnaveed/tap/display16x
```

The cask puts **Display 16X.app** in Applications and links the `display16x` command into Homebrew's `bin` folder. The tap has the cask from 0.5.0 on, and every release is installed from it on a clean Mac before its release run finishes.

**If Homebrew says the cask is unavailable or does not exist,** your copy of the tap is older than the cask, which is the case if you tapped it before 26 November 2026 with automatic updates off. Run `brew update` and try again. If it still fails, install the release ZIP below and please [open an issue](https://github.com/engrmnaveed/macdisplay-16x/issues).

- **Upgrade:** `brew upgrade --cask display16x`. If the app is running, Homebrew quits it, replaces it and opens it again. At the update from 0.5.3 or earlier to 0.5.4 or later the signature changes, so Homebrew may print "display16x's signer changed so macOS may prompt at next launch": give the Accessibility permission again, as described below.
- **Remove:** see [Remove Display 16X](#remove-display-16x).

## Install from the disk image

From 0.5.5, each release also has a disk image, `display16x-X.Y.Z-macos-arm64.dmg`, with the same app as the ZIP. The disk image is signed with the Developer ID and notarized by Apple, and so is the app on it.

Download the disk image and its `.sha256` file from the [releases page](https://github.com/engrmnaveed/macdisplay-16x/releases) into one folder, and check the download there. The commands use version 0.5.5 as an example.

```sh
shasum -a 256 -c display16x-0.5.5-macos-arm64.dmg.sha256
```

The disk image has a GitHub build-provenance attestation too. Before the release workflow attests and publishes it, it checks the image's own signature and ticket, and that the app on it is the workflow's own build of the tagged commit apart from its signatures. Check the attestation with the [GitHub CLI](https://cli.github.com/):

```sh
gh attestation verify display16x-0.5.5-macos-arm64.dmg \
  --repo engrmnaveed/macdisplay-16x \
  --signer-workflow engrmnaveed/macdisplay-16x/.github/workflows/release.yml
```

**The newest disk image, at an address that doesn't change:** [display16x-macos-arm64.dmg](https://github.com/engrmnaveed/macdisplay-16x/releases/latest/download/display16x-macos-arm64.dmg) always downloads the disk image of the release marked **Latest** on the releases page. If a fix to an older version is published after a newer one, the address goes on giving the newer one. The file is the same as that release's versioned disk image, byte for byte, which the release workflow makes sure of before it publishes. It has no `.sha256` file of its own, and the attestation is the versioned disk image's, so to check your download, take the versioned files above.

Then install the app:

1. Open the disk image. It holds **Display 16X** and a link to **Applications**.
2. Drag **Display 16X** onto **Applications**.
3. Eject the disk image in Finder.
4. Open Display 16X from Applications, as described under [Allow the first launch](#allow-the-first-launch). Don't open it from the disk image: that copy is gone once the image is ejected.

**What Homebrew does that the disk image and the ZIP don't:** the cask puts the `display16x` command on your `PATH`, linked into Homebrew's `bin` folder, `brew upgrade --cask display16x` updates the app, and `brew uninstall --cask --zap display16x` removes its settings folder too. From the disk image, the command is inside the app: link it as described under [Install the release ZIP](#install-the-release-zip). To update, download the newest disk image and replace the app in Applications. To remove the app, see [Remove Display 16X](#remove-display-16x).

## Install the release ZIP

Download `display16x-X.Y.Z-macos-arm64.zip` and its `.sha256` file from the [releases page](https://github.com/engrmnaveed/macdisplay-16x/releases) into one folder. Check the download and unpack it there. The commands use version 0.5.5 as an example.

```sh
shasum -a 256 -c display16x-0.5.5-macos-arm64.zip.sha256
ditto -x -k display16x-0.5.5-macos-arm64.zip .
```

The SHA-256 file only shows that the download is complete, since it comes from the same place. Each release also has a GitHub build-provenance attestation, made by this repository's release workflow for the tagged commit. From 0.5.4 the ZIP holds the workflow's own build of that commit, signed and notarized on the maintainer's Mac; the workflow checks that it is the same build apart from its signatures before it attests and publishes it. Check the attestation with the [GitHub CLI](https://cli.github.com/):

```sh
gh attestation verify display16x-0.5.5-macos-arm64.zip \
  --repo engrmnaveed/macdisplay-16x \
  --signer-workflow engrmnaveed/macdisplay-16x/.github/workflows/release.yml
```

Move **Display 16X.app** to Applications in Finder. To use the command line tool, link it into a folder on your `PATH`, for example:

```sh
mkdir -p ~/.local/bin
ln -sf "/Applications/Display 16X.app/Contents/MacOS/display16x" ~/.local/bin/display16x
```

To update, download the new ZIP and replace the app in Applications. At the update from 0.5.3 or earlier to 0.5.4 or later, give the Accessibility permission again, as described below.

## Allow the first launch

From 0.5.4, Display 16X is notarized, and Gatekeeper accepts it: there is no **Open Anyway** step. The first time you open a copy you downloaded, macOS may ask whether you want to open an app from the internet: click **Open**. The app's icon then appears in the menu bar. It has no Dock icon.

**Versions up to 0.5.3** are not notarized, so macOS blocks the first launch of a downloaded copy until you allow it:

1. Open Display 16X. macOS says it could not verify that the app is free of malware. Click **Done**. Don't click **Move to Trash**, which deletes the app.
2. Open **System Settings → Privacy & Security**.
3. Scroll to **Security** and click **Open Anyway** next to the message about Display 16X.
4. Enter your password or use Touch ID, then click **Open Anyway** in the dialog that follows.

The app's icon then appears in the menu bar. It has no Dock icon.

**If Open Anyway isn't there:** the button appears only after you try to open the app, and for about an hour after that. Open Display 16X again, click **Done** and go back to Privacy & Security. If the app went to the Trash, run `brew reinstall --cask display16x` or download the ZIP again.

To skip the prompt, remove the quarantine attribute from a copy you have checked:

```sh
xattr -dr com.apple.quarantine "/Applications/Display 16X.app"
```

The `display16x` command of those versions is checked the same way the first time it runs. If macOS blocks it in Terminal, allow it under Privacy & Security as above, or use the `xattr` command.

**After an update:** every version from 0.5.4 on is notarized, so an update needs no **Open Anyway** step either.

## Allow the brightness and volume keys

The brightness and volume keys need the Accessibility permission. Everything else works without it.

1. Click the Display 16X icon in the menu bar. The panel says when the keys need permission and opens the right page in System Settings.
2. In **System Settings → Privacy & Security → Accessibility**, switch on **Display 16X**. If it isn't listed, click **+** and choose it from Applications.
3. Close the panel and open it again.

macOS gives the permission to the app's signature.

**After the update from 0.5.3 or earlier to 0.5.4 or later:** those versions are ad hoc signed and the later ones are signed with the Developer ID, so the permission belongs to the version you replaced. The list still shows Display 16X switched on, but the keys do nothing. Select the **Display 16X** entry, remove it with **−**, add the app again with **+**, then close and open the panel. The same goes for builds you make yourself, which are ad hoc signed, after every rebuild.

**Between releases signed with the Developer ID:** each one satisfies the same signing requirement, which the release workflow checks before it publishes, and macOS ties the permission to that requirement, so it is meant to carry over with nothing to do. If the keys stop working after such an update although Display 16X is still switched on, remove the entry and add the app again as above, and please [open an issue](https://github.com/engrmnaveed/macdisplay-16x/issues).

To see how the installed app is signed, run:

```sh
codesign -d -r- "/Applications/Display 16X.app"
```

A requirement that starts with `identifier "com.16xbrains.macdisplay16x" and anchor apple generic` means the Developer ID, as from 0.5.4. It names the app's identifier and the developer's team, not the version, so it stays the same from release to release. One that is a `cdhash` means ad hoc, as for 0.5.3 and earlier and for builds you make yourself.

## Remove Display 16X

1. If you switched on opening at login in the app's settings window, switch it off there first, so macOS has no login item left pointing at a missing app.
2. If you used the Advanced features, remove what they left outside the app's folder while the app still runs. Removing the app does not do it, and `brew uninstall --zap` does not either. Each command prints what it will do, and asks for your administrator password with `--confirm`:
   - `display16x virtual discard all --confirm` discards your virtual screens and the color profiles macOS made for them.
   - `display16x override delete all --confirm` removes every display override Display 16X wrote. Then replug those displays, or log out and in, so macOS stops offering the added sizes. This one also works when the app is not running, as long as the app is still installed.
   - If a full reset moved macOS's saved display arrangements aside, `display16x override put-back --confirm` puts them back.
3. Quit Display 16X from its panel. Changes made over DDC, such as brightness and volume, stay in the monitor. HDR and a color profile you chose through the app stay too, as if you had set them in System Settings, where you can change them back.
4. Remove the app:
   - **Homebrew:** `brew uninstall --cask display16x`. Add `--zap` to also remove the settings folder.
   - **Disk image or ZIP:** move **Display 16X.app** from Applications to the Trash, and remove the link you made, if any, for example `rm ~/.local/bin/display16x`.
5. The settings are one folder. To remove them by hand:

   ```sh
   rm -rf ~/Library/Application\ Support/com.16xbrains.macdisplay16x
   ```

6. In **System Settings → Privacy & Security → Accessibility**, select **Display 16X** and remove it with **−**.

## Build from source

You need the Command Line Tools (`xcode-select --install`). Xcode is not required.

```sh
swift build
swift test
scripts/package-macos.sh
open "dist/Display 16X.app"
```

The app in `dist` is ad hoc signed for local use, so the Accessibility permission has to be given again after each rebuild. The [README](../README.md#build-and-run) says how to keep it with a certificate of your own, and the [release runbook](release.md) how releases are made.
