# Release runbook

A release is a tag. Pushing `vX.Y.Z` that matches [scripts/release-version](../scripts/release-version) runs **Release** ([release.yml](../.github/workflows/release.yml)). It builds the app, waits for the owner's approval, publishes the GitHub Release and updates the Homebrew cask.

**GitHub builds, the owner signs.** Releases are signed with the owner's Developer ID and notarized by Apple, from 0.5.4 on. The signing happens on the owner's Mac, to GitHub's own build of the tag, with one script he runs, [scripts/sign-release](../scripts/sign-release). From 0.5.5 the same run also makes a disk image from the signed app, which is signed and notarized as well, and a release carries it beside the ZIP. No certificate, key, password, notarization credential or Team ID is in this repository, its settings or its runs. Releases 0.2.0 to 0.5.3 were ad hoc signed.

**Every milestone is a release.** When a milestone is merged into `main`, its version is released: 0.2.0 for v0.2, 0.3.0 for v0.3, and so on. A fix between milestones is a patch version, such as 0.2.1. A release takes four steps:

1. [prepare](#1-prepare-the-version) the version in a pull request,
2. [tag](#2-tag-the-merged-version) the merged commit,
3. [sign GitHub's build](#3-sign-githubs-build) on the Mac that holds the Developer ID,
4. [approve Publish](#4-approve-publish).

## 1. Prepare the version

1. Wait until the milestone is merged into `main` and CI has passed there. Cut a branch from it, such as `release/0.6.0`, in a clean checkout.
2. Run the prepare step:

   ```sh
   scripts/prepare-release 0.6.0
   ```

   It writes the version to `scripts/release-version`, renames the `## Unreleased` section of [CHANGELOG.md](../CHANGELOG.md) to `## 0.6.0` with a new, empty `## Unreleased` above it, and moves the version in the examples of the [installation guide](install.md). It refuses a version that is not later than the current one, a dirty working tree, an empty `## Unreleased` section, and a version that is tagged already. `scripts/release-version` is the only place the version is written: the packaging script reads it for the bundle, and the ReleaseVersion build plugin writes it into the app and the `display16x` tool.
3. Edit the new section for someone who uses the app: one section per release, what changed, and plainly what was checked on hardware and what was not. Between releases, every change adds its entry under `## Unreleased`.
4. If the release changes how the app is signed or installed, update what the [installation guide](install.md) and the Install section of the [README](../README.md) say about it.
5. Preview the release notes. They are the changelog section followed by the standard text about the assets and how the app is signed:

   ```sh
   scripts/release-notes 0.6.0 developer-id
   ```

   The second argument is how the app is signed: `developer-id`, or `adhoc` for a repository that releases ad hoc (see [Signing](#signing)). A third, the tag of the last release, adds the sentence for users whose Accessibility permission does not carry over because the signer changed. The workflow passes both: the signature it read back from the app, and the last release's tag when the new app does not satisfy that release's designated requirement.

   Links in the changelog are relative to the repository, such as `docs/install.md#allow-the-brightness-and-volume-keys`, which leads to a missing page on the release page. The notes make each one a full link to the file at the release's tag, such as `https://github.com/engrmnaveed/macdisplay-16x/blob/v0.6.0/docs/install.md#…`. Links that are full already, and code between backticks, stay as they are.
6. Run the checks CI runs:

   ```sh
   scripts/check-identifiers.sh
   scripts/check-signing-material
   scripts/check-release-notes
   swift build
   scripts/unit-tests.sh
   scripts/package-macos.sh
   scripts/smoke-test.sh
   scripts/check-version.sh
   scripts/check-hardened-runtime.sh
   scripts/archive-macos.sh
   scripts/test-signing
   ```

   `check-release-notes` fails when the notes for the version, as Publish would print them, hold a link relative to the repository, or a link to a file at the release's tag that is not in the repository. `check-version.sh` fails when the bundle, the tool and the version file disagree, or when the changelog has no section for the version. `check-hardened-runtime.sh` fails when the private interfaces resolve differently under the hardened runtime, which notarization needs. Neither changes a display. `smoke-test.sh` and `display16x probe` read every connected monitor over DDC; on a Mac where a copy of Display 16X is in use, leave them to CI. The smoke test ends by starting the app for a few seconds with `scripts/start-check.sh`: in safe mode, with a settings folder of its own in a temporary folder, and it fails if the app crashes, quits or stops answering. Where a copy of Display 16X is running, it is skipped and says so. `test-signing` rehearses the signing scripts, see [Rehearse without a Developer ID](#rehearse-without-a-developer-id).
7. Commit, open a pull request into `main`, and merge it once CI passes.

## 2. Tag the merged version

Once the pull request is merged, and once a build of that commit, or of code that contains it, has run as the copy in daily use on the real displays, tag the tip of `main`. CI starts the app on a runner with no monitor, and the first v0.4 build crashed at start only where one was attached.

```sh
scripts/tag-release 0.6.0 --push
```

**When the release changes the signing flow,** such as 0.5.5, the first with a disk image, the owner tries the new steps first, on a local build, before the tag is pushed: once a tag is pushed, the release can only go forward. `scripts/sign-release notarize` runs every step of a release but the download and the upload, the disk image included, and uploads nothing ([On the owner's Mac](#on-the-owners-mac), step 4, says how). The trial is clean when:

- every answer line says yes, or `not checked (not notarized yet)` for a ticket before its notarization, and both `Notarization accepted: yes` and `Notarization of the disk image accepted: yes` are there;
- no line starts with `Not detached:`;
- the trial's disk image, named on the `Disk image:` line, opened in Finder, holds **Display 16X** and the link to **Applications**, and nothing else. Eject it again. It was made on this Mac, so it carries no quarantine attribute, and opening it shows nothing of what Gatekeeper does with a downloaded copy.

Tag only after a clean trial. For 0.5.4, the trial was what found the stop on `status` before any tag existed.

It fetches `origin/main` and tags its tip only when that commit holds the version in `scripts/release-version`, a `## 0.6.0` section in the changelog, and a passing **Build, test and package** check, when the tag does not exist yet, and when the `release` environment has `HOMEBREW_TAP_DEPLOY_KEY`, without which Publish would stop. Reading an environment's secret names needs administrator access; without it the script says so and leaves the check to Publish. Without `--push` it makes the tag and prints the command that pushes it. It changes nothing in the working tree, so it can run from any checkout. The tag ruleset lets only the repository's administrators create a `v*` tag. With `tag.gpgSign` set in git, the tag is signed.

## 3. Sign GitHub's build

The Release run builds the app as CI does, ad hoc signed, and keeps it as the run's artifact `display16x-macos-arm64`. Its summary then says to run the signing script. Once the job **Build and archive** has finished, on the Mac that holds the Developer ID, in an up-to-date checkout of `main`:

```sh
scripts/sign-release release 0.6.0
```

It works in `dist/sign-release/` and, in order:

1. reads `packaging/signing.local`, and finds the Developer ID Application identity of that team in the keychain, without printing its name ([one-time setup](#on-the-owners-mac));
2. finds the Release run of the tag `v0.6.0`, and **asks before it downloads** GitHub's build from it, with its size;
3. checks the build against its SHA-256 file, and that it is version 0.6.0;
4. signs a copy inside out, with the hardened runtime and a secure timestamp: the command line tool first, with the identifier `com.16xbrains.macdisplay16x.display16x`, then the app. macOS may ask whether codesign may use the key: click **Allow**, not Always Allow;
5. answers the questions [below](#what-each-answer-means) about the signed app, and stops at any no;
6. **asks before it sends** the app to Apple's notary service, waits for the answer, and staples the ticket to the app;
7. packs the stapled app again as `display16x-0.6.0-macos-arm64.zip` with its SHA-256 file, since a ZIP itself cannot be stapled, and answers every question again on that archive, unpacked as Homebrew unpacks it;
8. makes the disk image `display16x-0.6.0-macos-arm64.dmg` from the same stapled app: a copy of the app made without extended attributes, as the ZIP's is, and a link to `/Applications`, as a read-only zlib-compressed image (UDZO) on APFS, named **Display 16X**. No background picture and no window settings. It signs the image with the same identity, a secure timestamp and the identifier `com.16xbrains.macdisplay16x.dmg`, and answers the questions about it [below](#what-each-answer-means);
9. **asks before it sends** the disk image to Apple's notary service, waits for the answer, staples the ticket to the image, and answers every question again on the stapled image, mounted as a download is. A no stops the run: the app had been sent to Apple, and nothing is uploaded;
10. **asks before it uploads** the archive and the disk image, each with its SHA-256 file, to a draft release for `v0.6.0`. A draft is seen only by the repository's writers; Publish turns it into the release.

**Why two submissions to Apple.** Apple's [Packaging Mac software for distribution](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution) [S9] says to notarize only the outermost container, and the service tickets what is nested in it too ([S4]). Here the ZIP needs an app with its own ticket, since a ZIP cannot be stapled, and the app on the disk image should carry its own ticket as well, so that a copy dragged to Applications has it. An app stapled after the image is made would mean a new image, whose bytes no longer match the image's ticket. So the app goes to Apple first, as before, and is stapled; the image is made from that app, then sent and stapled. The first ticket covers the app and the tool inside it; the second covers the image and, by [S4], what is in it.

It prints only its own lines: the questions it asks, yes or no answers, and one sentence when something stops it. A stop that is not one of the script's own answers, such as an error in the script itself, still ends with one line, `FAILED: The script stopped on an error of its own, not on one of its answers.`, followed by whether anything had been sent to Apple by then and where the log is. What the tools say, such as codesign's and notarytool's output and Apple's notarization log, goes to a file under `~/Library/Logs/Display 16X signing/` that only you can read. The script names the file and prints nothing from it, because those tools print the team and the certificate's name. Keep that file to yourself: never paste it into an issue, a pull request or a chat.

Run it again if anything went wrong after the upload: it replaces the draft's files. It never touches a published release. A run that stops after the app was notarized, such as at the question about the disk image, has uploaded nothing; the next run signs and sends a fresh copy of both.

## 4. Approve Publish

**Publish** waits in the `release` environment for a required reviewer. This is the release's one approval: give it after step 3. GitHub notifies the reviewer that a deployment to `release` waits. In the run (**Actions → Release →** the run for the tag), click **Review deployments**, tick **release**, and click **Approve and deploy**. **Reject** stops the run with nothing published. A pending review expires after 30 days.

After approval, Publish, on a Mac runner:

- checks that `HOMEBREW_TAP_DEPLOY_KEY` is set and can write to [engrmnaveed/homebrew-tap](https://github.com/engrmnaveed/homebrew-tap), and stops before anything is published if it cannot,
- takes GitHub's build from the run, and the signed archive and the disk image, each with its SHA-256 file, from the draft release. With no draft, a draft without the disk image, or a draft that holds anything else, it stops with nothing published, names what is missing and says what to do. The only other files it lets pass are the two it adds itself below, which an earlier attempt may have left,
- runs [scripts/check-signed-archive](../scripts/check-signed-archive), the same check the signing script ran, against GitHub's build, on the archive and then on the disk image (`--image`); when the image passes, [scripts/release-files](../scripts/release-files) copies it to `display16x-macos-arm64.dmg`, [its name without the version](#one-address-for-the-newest-disk-image),
- unpacks the archive with `unzip` as Homebrew does, verifies the signature and the version, reads the signature back to make sure it is what the release says, and starts the app with `scripts/start-check.sh` for a few seconds,
- compares the app with the published release just below it ([same signer](#same-signer-as-the-last-release)),
- renders the cask with `scripts/render-cask` and the notes with `scripts/release-notes`, and attests build provenance for the archive and the versioned disk image in one attestation (**What to attest** prints the two),
- adds the cask and the image's copy to the draft, downloads the whole draft again, and goes on only if it holds exactly the files this run checked and made, byte for byte, with the two disk images one and the same file. Otherwise it stops and names the files,
- publishes the draft, marked as the latest release unless a later version is published already. With immutable releases on, its assets and its tag cannot be changed afterwards; its title and notes can still be edited,
- commits `Casks/display16x.rb` to the tap with the deploy key, unless a later version is published already, whose cask the tap keeps. The tap is shared with DiskUse16x, so when one of its commits lands at the same moment, the job starts again from the tap as it is, up to three times. If the push still fails, the job fails, and the cask is [committed by hand](#commit-the-cask-by-hand).

Then **Install from the tap** ([tap-install.yml](../.github/workflows/tap-install.yml)) runs `brew install --cask engrmnaveed/tap/display16x` on a macOS runner that has never had Display 16X, checks that Homebrew, the app and the linked `display16x` command all say the version the tap should hold, and removes the app again. See [When Install from the tap fails](#when-install-from-the-tap-fails).

**Why the release did not finish** runs only when Publish or Install from the tap did not succeed, and only reads. It writes to the run summary whether a release exists for the tag, which jobs failed or were cancelled, and, for a job GitHub found no runner for, how to run it again.

### One address for the newest disk image

https://github.com/engrmnaveed/macdisplay-16x/releases/latest/download/display16x-macos-arm64.dmg gives the disk image of the release marked latest, so a page can link to it once and never be edited. GitHub's `releases/latest/download/` address needs the file's exact name [S10], so every Developer ID release from 0.5.5 on carries its image a second time as `display16x-macos-arm64.dmg`.

- **When an older line is released after a newer one,** Publish does not mark it latest, and the address goes on serving the newer release.
- **The copy is made in Publish,** on the runner, from the image that has just passed its check there. So it cannot come from an image that failed, nobody stages two files that could differ, and the owner's run, its questions and what goes to Apple stay as they are.
- **It has no `.sha256` file.** Its digest is the versioned image's, whose file is beside it. A checksum fetched from an address that moves could belong to a newer release than the image fetched before it, and refuse a good download.
- **The attestation is the versioned image's.** The copy is the same file, byte for byte, which Publish checks before it publishes, and it is not attested a second time: two names would share one digest, which the attestation action's README does not say it takes, and the step runs only after the tag is pushed.
- **An ad hoc release has no disk image,** and so not this file either.

### Same signer as the last release

The Accessibility permission for the brightness and volume keys belongs to the app's designated requirement, and Homebrew uses the same requirement to decide whether an upgrade keeps the first-launch approval. Publish downloads the release just below this one and checks whether the new app satisfies its requirement. It prints no requirement: a Developer ID's names the team.

- The release below was ad hoc signed, as every release up to 0.5.3 was: the notes tell its users to grant Accessibility once more. 0.5.4's notes say so.
- The new app satisfies it: the permission and the approval carry over. This is the normal case between two Developer ID releases.
- Neither: a warning, **Signer changed**, and the notes say what users do.

**When two runs wait,** they can be approved in either order. The higher version stays the latest release and keeps the tap. A lower version that is still waiting is left out of the comparison, and the run says so under **Earlier version not published**. That matters only when the two are signed differently: approve the lower one first, or print the notes with the sentence, such as `scripts/release-notes 0.6.1 developer-id v0.6.0`, and replace them with `gh release edit v0.6.1 --notes-file` and that text.

### If a job fails or never starts

If a job fails before **Publish** publishes, nothing is published. Fix the cause on `main`, delete the tag if your rules allow it, and tag again, or move on to the next patch version. Once Publish has published the release, the version is used up: fix forward with the next patch version.

When Publish stops because no signed archive is staged, run `scripts/sign-release release X.Y.Z`, then **Re-run failed jobs** on the run. Publish asks for approval again.

When Publish stops because the draft holds another file, or not the files it checked, delete the draft on GitHub first: `scripts/sign-release` replaces the files it stages and leaves any other where it is. Publish's own two files, the cask and the image's copy, may stay: the next attempt replaces them.

A job can also end without running at all. When GitHub has no runner for it, most often a macOS one, the job waits and is then cancelled, with the annotation "The job was not acquired by Runner of type hosted even after multiple attempts". Nothing was published, and nothing needs undoing. The last job says so in the run summary. Run it again from the run's page with **Re-run failed jobs**, or:

```sh
gh run rerun RUN_ID --failed
```

It runs the cancelled job and the jobs after it again, keeps the jobs that passed, and asks for the approval of **Publish** again. The tag and a staged draft stay as they are. GitHub offers no setting for how long a hosted job may wait; [githubstatus.com](https://www.githubstatus.com) says when GitHub Actions is degraded.

## What each answer means

`scripts/sign-release` and `scripts/check-signed-archive` print these lines, each followed by `yes`, `no`, or `not checked` with the reason. Any no stops the script, and stops Publish.

| Line | Yes means | How it is found |
| --- | --- | --- |
| A valid Developer ID Application identity of the team is in the keychain | The keychain holds a valid identity of that kind whose name ends with the team in your settings. With two, such as during a renewal, the one that expires last signs | `security find-identity -v -p codesigning`, and for two, each certificate's end date |
| GitHub's build matches its checksum | The download is the archive the run made | `shasum -a 256 -c` |
| Signature verifies | The app and everything in it are signed and unchanged since | `codesign --verify --deep --strict` [codesign(1)] |
| Signed by a Developer ID Application identity | Both executables are signed by a Developer ID Application certificate that Apple issued [S8] | `codesign --verify -R` with Apple's anchor and the Developer ID fields, `anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13]`: the issuer is Apple's Developer ID Certification Authority and the certificate is a Developer ID Application one [S8]. It tests the certificates' Apple fields, not their names, and prints nothing about them |
| Hardened runtime on | Both executables carry the `runtime` flag, which notarization requires [S1] | `codesign -dvv` |
| Secure timestamp present | Both signatures carry Apple's timestamp, which notarization requires [S1] | A `Timestamp=` line in `codesign -dvv`, as a Developer ID signature showed on the first signed run, 18 December 2026 |
| No get-task-allow | No executable lets a debugger attach, which a distribution build must not [S2] | `codesign -d --entitlements -` |
| Signing identifiers as expected | The app is `com.16xbrains.macdisplay16x` and the tool `com.16xbrains.macdisplay16x.display16x`, the bundle ID it would have [S2] | `codesign -dvv` |
| Same private interfaces under the hardened runtime | The private interfaces the app resolves at run time resolve the same in the signed tool as in GitHub's build | `scripts/check-hardened-runtime.sh`, which runs the signed tool. It runs only once "Same build" is yes; otherwise nothing is run and this answer is no |
| Notarization accepted | Apple's notary service answered Accepted, not Invalid or Rejected [notarytool(1)] | `xcrun notarytool submit --wait` |
| Ticket stapled | Apple's ticket is attached to the app, so Gatekeeper accepts it offline [stapler(1)] | `xcrun stapler validate` |
| Gatekeeper accepts | macOS would run the app as downloaded: Gatekeeper, XProtect and the rest [syspolicy_check(1)] | `syspolicy_check distribution`. Its manual does not give its exit status; it exited 0 on the stapled app of the second signed run, 18 December 2026 |
| Same build as GitHub's, apart from the signatures | Every file but the signature's own is GitHub's, byte for byte, and both executables are GitHub's once their signatures are removed | See below |

The disk image gets these first, about the image itself, then every line above about the app on it. The check works on a copy of the image in its own folder, and mounts it read-only and hidden (`hdiutil attach -readonly -nobrowse -noautoopen`) at a mount point of that run only. It detaches it again however it ends, on an error of its own and on an interruption too, and never touches an image another run left attached.

| Line | Yes means | How it is found |
| --- | --- | --- |
| Disk image is intact | The image's own checksums match its data. A damaged image is not mounted | `hdiutil verify` [hdiutil(1)], which Apple's [S4] names for a damaged image |
| Disk image signature verifies | The image is signed and unchanged since | `codesign --verify --strict` |
| Disk image signed by a Developer ID Application identity | The same requirement as for the app, on the image's signature | `codesign --verify -R`, as above |
| Disk image secure timestamp present | The image's signature carries Apple's timestamp | A `Timestamp=` line in `codesign -dvv` |
| Disk image signing identifier as expected | `com.16xbrains.macdisplay16x.dmg`: the app's bundle ID in front, and different from the code's, as [S9] asks | `codesign -dvv` |
| Disk image ticket stapled | Apple's ticket is attached to the image | `xcrun stapler validate`, which takes UDIF images [stapler(1)] |
| Disk image holds the app and the Applications link only | The volume's root, hidden entries included, holds **Display 16X.app** and a link named Applications to `/Applications`, nothing else. Measured on macOS 27.2.1: a volume mounted read-only gets no entry of the system's own | A list of the mounted volume's root |

`syspolicy_check` is not given the image: its manual speaks of app bundles. It answers **Gatekeeper accepts** for the app on the mounted image, and is asked only about an app with a Developer ID signature and its ticket; anything else is no without asking. What Gatekeeper says when a person opens the downloaded image is not something these scripts can ask without `spctl`, which they never run: the owner checks it by opening the published image ([still to be seen](#rehearse-without-a-developer-id)).

**Why an image's bytes are never compared.** Two images made from the same folder never have the same bytes: measured on 18 December 2026, each had its own APFS volume UUID, CRC32 and compressed data, sizes a few bytes apart, while the files on them, their modes and times, were the same. Signing and stapling change the bytes again. So the check compares what the volume holds, and the app on it by the "same build" rule below.

**How "same build" is decided.** It is decided first, from the files' bytes alone, before anything in the signed archive is run. Removing both signatures with `codesign --remove-signature` does not always give the same bytes. When a larger signature, such as a Developer ID one with its certificates, needs more room, codesign grows the size the `__LINKEDIT` segment takes in memory, and removing the signature does not shrink it back. So the check removes both signatures, sets that one 8-byte field to zero in both copies, and then wants them identical. Measured on this project's own binaries: copies signed ad hoc with other options, identifiers, requirements and signature sizes matched GitHub's this way, byte for byte apart from that field, and a changed byte anywhere else is refused (`scripts/test-signing`). A Developer ID signature matched the same way on the first signed run, 18 December 2026. The `_CodeSignature` folder, and the ticket that stapling adds as `Contents/CodeResources`, are left out of the comparison. Stapling adds no other file: on the second signed run, 18 December 2026, "same build" was yes on the stapled archive.

`not checked` appears in two places only: a rehearsal, which is signed ad hoc and never notarized, and the checks right after signing, before the app, or the disk image, has been notarized.

## When notarization fails

The script prints `Notarization accepted: no`, or `Notarization of the disk image accepted: no`, and stops, with one of these lines. Nothing was uploaded, and nothing on GitHub changed.

- `Apple did not accept the app.` or `Apple did not accept the disk image.` Apple answered Invalid or Rejected: follow the steps below.
- `Apple had not answered within 30 minutes.` The script waits that long, and then notarytool ends while Apple goes on with the submission [notarytool(1)]. Run the script again later; it signs and sends a fresh copy, and Apple's answer to the first one no longer matters.
- `notarytool's answer could not be read as Accepted, Invalid or Rejected.` notarytool stopped before Apple answered, for example because the profile's credentials were refused or the network went away, or its answer and Apple's log disagree. The log says which; fix that and run the script again.

1. Open the log the script named. Its notarization part is Apple's own JSON log of the submission, with an `issues` list. It is private: read it yourself, and do not paste it anywhere.
2. Apple's [Resolving common notarization issues](https://developer.apple.com/documentation/security/resolving-common-notarization-issues) [S3] explains each kind of issue. The answers above already rule out the most common: no Developer ID, no hardened runtime, no secure timestamp, get-task-allow.
3. A message about the account rather than the app, such as an agreement that has not been accepted, is fixed on Apple's developer site, by the account holder.
4. To share what went wrong with someone helping, give the issue's kind in your own words, never the log or the submission's details. If more needs to be printed by the script to diagnose it, decide that together, and add it as a fixed yes or no line.

Never sign the app again after stapling: signing invalidates the ticket [stapler(1)]. Run the whole script again instead.

## One-time setup

### On the owner's Mac

These are the owner's own steps, in his own Terminal and in Apple's own dialogs. Nobody else types a password, handles a certificate or a key, or reads the keychain.

1. **The Developer ID Application certificate,** with its private key, in the login keychain, with Apple's intermediate certificates installed so that it shows as valid [S5, S6]. Keep a backup of it outside every repository.
2. **A notarytool keychain profile.** Make an app-specific password for the Apple Account [S7], then store it once, under a name of your choice:

   ```sh
   xcrun notarytool store-credentials "<profile name>"
   ```

   With only the profile name given, notarytool asks for the rest, so nothing lands in the shell's history [notarytool(1)]. With `notarytool` 1.1.4 it first asks for the path to an App Store Connect API key: leave it empty, and it switches to an app-specific password and asks for the Apple ID, the password (not shown as you type) and the Team ID, in that order. It checks them before saving, then says "Credentials validated" and "Credentials saved to Keychain". Seen on 17 December 2026.
3. **The local settings.** Copy the example and fill in the copy in an editor: the Team ID from the account's membership details, and the profile name from step 2.

   ```sh
   cp packaging/signing.local.example packaging/signing.local
   open -e packaging/signing.local
   git check-ignore -v packaging/signing.local
   ```

   The last command must name the `.gitignore` line that keeps the file out of git. The script reads only its three keys, line by line, and never runs it.
4. **A first trial, nothing published.** On a local build:

   ```sh
   scripts/package-macos.sh
   scripts/sign-release sign
   scripts/sign-release notarize
   ```

   `sign` signs a copy and answers the questions; nothing leaves the Mac. `notarize` goes through every step of a release but the download and the upload, in `dist/sign-release/`: it signs a copy, asks, sends it to Apple, staples the ticket and archives it, then makes the disk image from the stapled app, signs it, asks again, sends it, staples its ticket and checks it as a download. It ends with the `Archive:` and `Disk image:` lines and "Nothing was uploaded to GitHub." A no to the disk image's question ends it with the same sentence as in a release. Every line should say yes. Before a release that changes the signing flow, this is the trial [step 2](#2-tag-the-merged-version) asks for.

### On GitHub

These live on GitHub, not in the repository.

- **Settings → Environments → `release`:** add yourself, or the release owners, as required reviewers. Under deployment branches and tags, allow only tags matching `v*`. Without a reviewer, a tag push publishes at once. Add the `HOMEBREW_TAP_DEPLOY_KEY` secret here, as described under [Add the deploy key](#add-the-deploy-key). No release is published without it.
- **Settings → Environments → `release-signing`:** no longer used. It holds no secrets; delete it.
- **Settings → Secrets and variables → Actions → Variables:** leave `RELEASE_SIGNING` unset. See [Signing](#signing).
- **Settings → Rules → Rulesets:** protect tags matching `v*` from creation, update and deletion by anyone outside the release owners. Protect `main` with required pull requests and the CI check **Build, test and package**.
- **Settings → General → Releases:** enable immutable releases, so a published release's assets and tag cannot be replaced. A draft stays changeable until it is published.
- **Settings → Security → Private vulnerability reporting:** enable it so people can report a vulnerability privately.

## Signing

| Signed with | First launch | After an update |
| --- | --- | --- |
| Developer ID, notarized and stapled (from 0.5.4) | No Open Anyway step: Gatekeeper accepts it | Meant to keep the Accessibility grant and Homebrew's approval, since every release satisfies the same requirement. The grant was seen to carry over once, from a signed trial copy of 0.5.3 to 0.5.5 |
| Ad hoc (0.2.0 to 0.5.3, and a repository without a Developer ID) | Allowed by hand in Privacy & Security | Allowed by hand again, and Accessibility granted again: remove the old entry, add the new one |

The change from ad hoc to the Developer ID costs users their Accessibility grant once, with 0.5.4; its notes say so on their own. The project certificate of [decision 12](roadmap.md#5-open-decisions) was never made: on 17 December 2026 the owner decided to go from ad hoc straight to the Developer ID.

**Ad hoc releases.** A repository without a Developer ID, such as a fork, releases ad hoc by setting the repository variable `RELEASE_SIGNING` to `adhoc`. Publish then publishes GitHub's build as it is, with a warning in the run and its summary, and the cask and notes describe an ad hoc app. An ad hoc release has no disk image: it would hold the same app as the ZIP, not notarized and needing the same **Open Anyway** step, and only a fork would ever build it. The rehearsal still makes an ad hoc image, to run every line of it that needs no Apple. Without the variable, a release is a Developer ID release and never falls back to ad hoc on its own: with no signed archive staged, it stops.

**Builds for development** stay ad hoc and need no settings. To keep the Accessibility grant across rebuilds on your own Mac, sign them with a code signing certificate of your own ([decision 6](roadmap.md#5-open-decisions)): `DISPLAY16X_SIGN_IDENTITY="name" scripts/package-macos.sh`. `DISPLAY16X_HARDENED_RUNTIME=1 scripts/package-macos.sh` signs with the hardened runtime, to try a build under it.

## Rehearse without a Developer ID

The signing scripts run here, in CI and on any Mac without a Developer ID, signed ad hoc with the hardened runtime, with no settings, no keychain, no Apple and no GitHub:

```sh
scripts/sign-release --self-test
scripts/sign-release --rehearse sign
scripts/sign-release --rehearse notarize
scripts/sign-release --rehearse release 0.6.0 dist/display16x-0.6.0-macos-arm64.zip
scripts/test-signing
```

In a rehearsal, made-up answers in the shape of notarytool's stand in for Apple's ([scripts/fixtures/notary](../scripts/fixtures/notary)), so every line of notarization but the three calls to Apple runs: reading the answer and Apple's log, the answer's line, and what follows stapling. `DISPLAY16X_REHEARSAL_NOTARY` picks the answer for both submissions: `accepted` (the default), `invalid`, `in-progress`, `unreadable`, or `disagree`, an accepted answer whose log says Invalid; or `image-invalid`, the app accepted and the disk image refused. A real run never reads it.

`test-signing`, which CI runs on every build:

- runs the self-test and the rehearsed release;
- rehearses `notarize` with each made-up answer, and makes sure only an accepted one goes on to the archive and the disk image, that it uploads nothing and leaves no image attached, and that a refused disk image stops it after the app was accepted;
- checks that no script sets a name zsh already has, such as `status`, `path` or `commands`, from a fixed list ([scripts/fixtures/zsh-parameters.txt](../scripts/fixtures/zsh-parameters.txt)) so the answer does not depend on who runs it; `IFS` and the locale names may be set for one command, as in `LC_ALL=C sort`;
- checks that a stop the scripts do not report themselves ends with one FAILED line, including the first signed run's own bug put back into a copy of the script;
- makes sure the check says no to a changed file, a changed executable, get-task-allow, no hardened runtime and AppleDouble files, and yes to a larger signature;
- makes ad hoc disk images as the release makes them, and makes sure the check says no to another app on the image, a changed file in the app, an extra executable beside the app, a link that does not point to `/Applications`, an image with no ticket where it must have one, and a damaged image, and yes to a good one;
- makes sure no image is left attached after any of them, nor after a check that stops on an error of its own or is interrupted right after it mounted the image, and that an image another run left attached is neither in the way nor touched;
- makes the image's copy under its name without the version, and makes sure an image that fails its check gives none and takes away an older one; and compares made-up drafts with the checked files: no for a copy that differs, a missing copy, two images replaced after the check, and a file nobody checked.

**What only the owner's signed runs can show**, because no rehearsal reaches it. The first one, `scripts/sign-release notarize` on 18 December 2026, found the identity from the Team ID and the kind, and answered yes to the requirement, the secure timestamp and "same build" on a real Developer ID signature. Apple accepted the app, and notarytool's JSON answer carried its `status` key as the script reads it. The script then stopped on a bug of its own before it read that answer, since fixed. The second, the same day, ran to the end: Apple's answer read as accepted, the ticket stapled, the archive made again, and every answer yes on it as users get it, the ticket and Gatekeeper's included. The files it left show that notarytool's JSON answer carried an `id` the script read, and that `notarytool log` with the keychain profile wrote Apple's log.

The first release signed this way, 0.5.4, ran every other step for the first time, the same day. `scripts/sign-release release 0.5.4` found the tag's Release run, downloaded GitHub's build, which matched its checksum, and signed it. Every answer after signing was yes, "same build as GitHub's" among them, Apple accepted the app, and on the archive as users get it every answer was yes, the ticket and Gatekeeper's included. It staged the signed archive on a draft release. Publish, once approved, passed every step with the Developer ID archive: it took the archive from the draft, checked it against GitHub's build and as Homebrew unpacks it, started the app, compared it with the last release, rendered the cask and the notes, attested the archive, published the release and updated the tap. **Install from the tap** passed. Two small defects showed, both since fixed: the download question gave the size as 1 MB for a build of 6,161,164 bytes, and a link in the notes, relative to the repository, led to a missing page until the published notes were corrected by hand.

The disk image was tried the same day, before 0.5.5 was tagged, with `scripts/sign-release notarize` on a local build. Apple accepted the app and then the image, and every answer was yes, before the image was sent and after its ticket was stapled: the Developer ID signature, the secure timestamp and the identifier on the image, its ticket, its two entries, and for the app on the mounted image its own ticket and Gatekeeper's answer. No image was left attached, and nothing was uploaded.

0.5.5, the first release with a disk image, then ran the rest, the same day. `scripts/sign-release release 0.5.5` ended with the archive and the image on the draft, every answer yes. Every step of Publish passed on a runner with macOS 26.7.3: the image's check, Gatekeeper's answer about the app on the mounted image among it; the attestation of the archive and the versioned image; the copy under the name without the version joining the draft, and the draft's comparison; and the release. The lasting address gives that image. The feasibility notes have the [details](feasibility.md#the-release-of-055-the-first-with-a-disk-image-18-december-2026).

Still to be seen:

- with two certificates of the team, choosing between them with `security find-certificate` and `openssl`;
- a person dragging the app from the downloaded disk image to Applications and opening it with no **Open Anyway** step. The owner has opened the image itself: Finder shows the app and the link to Applications, and nothing else;
- `brew upgrade` from one Developer ID release to the next, such as 0.5.4 to 0.5.5, and whether Homebrew's approval carries over. The Accessibility permission did once, from a signed trial copy of 0.5.3 to 0.5.5 installed fresh from the tap;
- `gh attestation verify`, run by a person on a downloaded file;
- a second attempt of Publish with its own two files already on the draft. A stand-in for `gh` was used for that, not GitHub.

## Signing material stays out

[scripts/check-signing-material](../scripts/check-signing-material) fails when a certificate, a key, a provisioning profile, `packaging/signing.local`, or a Team ID where one is written is in a tracked file, or in the message of a commit not yet on `origin/main`. Where `packaging/signing.local` exists, it also looks for that Team ID anywhere. It names the file and line, never the value. Run it before every push; CI runs it on every build.

## Homebrew tap

The cask is published through the public tap [engrmnaveed/homebrew-tap](https://github.com/engrmnaveed/homebrew-tap), next to DiskUse16x's, so users run `brew install --cask engrmnaveed/tap/display16x`. The template is [packaging/homebrew/display16x.rb.in](../packaging/homebrew/display16x.rb.in): it installs the app, links the `display16x` command, requires Apple silicon and macOS 14, quits the app before an upgrade (Homebrew reopens it afterwards), and its `zap` removes the app's settings folder. `scripts/render-cask VERSION SHA256 SIGNING` fills it in; an ad hoc cask carries caveats about the first launch and Accessibility, a Developer ID cask none.

### Add the deploy key

Once, on a Mac with the GitHub CLI:

1. Make a key pair for this repository alone, so it can be revoked without touching DiskUse16x's:

   ```sh
   ssh-keygen -t ed25519 -N '' -C 'macdisplay-16x release' -f display16x-tap
   ```

2. Add the public key to the tap as a deploy key with write access, under **engrmnaveed/homebrew-tap → Settings → Deploy keys → Add deploy key**, titled "macdisplay-16x release", with **Allow write access** ticked. Or:

   ```sh
   gh repo deploy-key add display16x-tap.pub --repo engrmnaveed/homebrew-tap --title 'macdisplay-16x release' --allow-write
   ```

3. Store the private key as `HOMEBREW_TAP_DEPLOY_KEY` in the `release` environment of this repository, then delete both files:

   ```sh
   gh secret set HOMEBREW_TAP_DEPLOY_KEY --env release --repo engrmnaveed/macdisplay-16x < display16x-tap
   rm display16x-tap display16x-tap.pub
   ```

**Without the key, or with a key that cannot write:** `scripts/tag-release` refuses to tag while the secret is missing, and Publish stops at its first step, before anything is published. Add or replace the key as above, then use **Re-run failed jobs** on the run.

### Commit the cask by hand

When Publish published the release but its push to the tap failed, commit the release's `display16x.rb` yourself, here for 0.5.3. The tap holds one version, so only the newest release needs it:

```sh
gh repo clone engrmnaveed/homebrew-tap && cd homebrew-tap
gh release download v0.5.3 --repo engrmnaveed/macdisplay-16x --pattern display16x.rb --output Casks/display16x.rb --clobber
git add Casks/display16x.rb && git commit -m "display16x 0.5.3" && git push
```

Then check it the way the release does:

```sh
gh workflow run tap-install.yml --repo engrmnaveed/macdisplay-16x -f version=0.5.3
```

### When Install from the tap fails

The release and the tap's commit exist by then, so look at what users get before anything else. The job's log has brew's own output:

- **"Cask 'display16x' is unavailable" or "does not exist":** the tap has no `Casks/display16x.rb`. [Commit the cask by hand](#commit-the-cask-by-hand).
- **The tap installed another version:** a later release holds the tap, or the push did not land. Compare `Casks/display16x.rb` in the tap with the release's `display16x.rb`.
- **A checksum mismatch or a failed download:** the cask in the tap does not match the release's ZIP. Commit the release's own `display16x.rb` by hand, which carries the ZIP's digest.
- **The app or the `display16x` command says another version, or a signature does not verify:** the published ZIP is wrong. Its assets cannot be replaced, so fix forward with the next patch version.
- **The job never got a runner:** **Re-run failed jobs**. Nothing else runs again.

After a fix, run `gh workflow run tap-install.yml --repo engrmnaveed/macdisplay-16x -f version=X.Y.Z` to check again.

## Sources

The manual pages of the Command Line Tools on macOS 27.2 (`notarytool` 1.1.4): `codesign(1)`, `notarytool(1)`, `stapler(1)`, `syspolicy_check(1)`. Apple's pages S2, S4 and S8 were read for this runbook on 17 December 2026; the others are Apple's pages on the steps they are named for.

- [S1] Apple: [Notarizing macOS software before distribution](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
- [S2] Apple: [Creating distribution-signed code for macOS](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac): sign inside out, never with `--deep`; `-o runtime` and `--timestamp` for Developer ID; `-i` with "the bundle ID the code would have" for a nested tool; get-task-allow is rarely right for a distribution build
- [S3] Apple: [Resolving common notarization issues](https://developer.apple.com/documentation/security/resolving-common-notarization-issues)
- [S4] Apple: [Customizing the notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow): `ditto -c -k --keepParent` for the ZIP to submit; a ZIP cannot be stapled, so the stapled app is archived again
- [S5] Apple: [Create Developer ID certificates](https://developer.apple.com/help/account/certificates/create-developer-id-certificates)
- [S6] Apple: [Apple PKI](https://www.apple.com/certificateauthority/), for the intermediate certificates
- [S10] GitHub: [Linking to releases](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases), read on 18 December 2026: `/releases/latest/download/` and the asset's name link to an asset of the latest release
- [S9] Apple: [Packaging Mac software for distribution](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution), read on 18 December 2026: sign a disk image with the Developer ID Application identity, `--timestamp` and an identifier with the bundle ID in front that differs from the code's; "only notarize the outermost container"; staple the file you distribute; it names UDZO as the format a disk image made by a third-party tool must have
- [S8] Apple: [TN3127: Inside Code Signing: Requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), read on 17 December 2026: `anchor apple generic`, `certificate 1` as the leaf's issuer, and the fields 1.2.840.113635.100.6.2.6 (the Developer ID Certification Authority) and 1.2.840.113635.100.6.1.13 (a Developer ID Application certificate; an Installer one carries .6.1.14)
- [S7] Apple Support: [app-specific passwords](https://support.apple.com/en-us/HT204397), the article `notarytool(1)` points to
- Homebrew: [Cask Cookbook](https://docs.brew.sh/Cask-Cookbook) and [Tap Trust](https://docs.brew.sh/Tap-Trust)
