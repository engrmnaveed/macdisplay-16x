# The journey video

How Display 16X was built, told from the development side, for the 16X Brains channel. At most five minutes, 16:9, narrated by a synthetic voice, with the captions in the `.srt` and no music. The maintainer is not named or shown; the studio is credited as "16X Brains" with 16xbrains.com.

```sh
scripts/video/make-video docs/video/journey/journey.video
```

The voice is `phonon:31m-en` (103 MB, Apache 2.0 by `ollama show phonon:31m-en --license` and its model card, which allows commercial use), spoken through the Ollama running on this Mac: start Ollama and `ollama pull phonon:31m-en` once, Ollama 0.40.9 or later on Apple silicon. Never `latest` or another phonon model: the 40M and multilingual ones are non-commercial. Each line is spoken once and kept under `renders/video/journey/voice/`. A rebuild uses the kept lines and gives the same cut, byte for byte; only a changed line is spoken again, and that is a new take.

The command draws the app if its renders are missing, speaks the narration, draws the diagrams, and writes everything into `renders/video/journey/`, which git ignores: `journey.mp4`, `journey.srt` (the captions, for YouTube's CC menu), `journey-description.txt` (title and description with chapter times), `journey-thumbnail.png`, `journey-storyboard.png` and `journey-script.txt`. Add `--fresh` after an interface change. The tool and its options are in [scripts/video/README.md](../../../scripts/video/README.md).

| File | What it holds |
|---|---|
| `journey.video` | The scene list: every scene in order, what is on screen, the headline and the captions. This is the script. Each scene names its claims in a comment. |
| `journey.description` | The title and the description for YouTube; the tool fills in the chapter times and the length. |
| `sources.md` | One line per claim the video makes, with the file line or command that shows it. |
| `diagrams/*.svg` | The drawn diagrams of how the work was organised. Pictures of the app are never drawn: they are renders of the app from made-up monitors. |
| `thumbnail.svg` | The thumbnail's background, approved by the owner; the tool lays the app's panel over it. |

The diagrams take the whole frame: 1920 × 1080 points at two pixels a point (`width="3840" height="2160"`), with no background of their own; each `viewBox` starts above the drawing so that it sits in the middle of the frame. The tool draws them with WebKit; they are kept to attributes and fonts named in full (Avenir Next Medium, Demi Bold, Heavy), so `sips -s format png` previews them exactly.

## Changing it

- **A caption or a headline:** edit the scene in `journey.video`. If it states a fact, check its line in `sources.md`, and add one if the fact is new. Run the command with `--storyboard` to see every scene without rendering the video.
- **A number:** take it again with the command in `sources.md`, and change the scene and the sources line together.

## Decided by the owner, 18 December 2026

- **After the approved cut, two changes:** the voice says "16X" for the studio and "MacDisplay" for the app, with the full names only now and then (the README quote and the end card); and the video tells the journey as a story and case study, with no exact dates on screen or in the voice. The dated timeline became a journey map (`diagrams/journey-map.svg`).
- **Story:** "Agents do the typing. We own the decisions." How the work was run and kept honest, with the faults the record states plainly.
- **Words:** first captions only; then, after the first cut, the owner asked for a voice. macOS's own voices may not be published (its licence, section F), so the narration is `phonon:31m-en` through Ollama, downloaded with the owner's yes. The captions moved from the picture to the `.srt`. No music.
- **The maintainer** is not named or shown, and is called "the maintainer at 16X Brains", as the README says it.
- **The studio** is credited as "16X Brains" with 16xbrains.com, at the start and on the end card. No logo.
- **The repository's address** goes in the YouTube description only, not on screen.
- **The narrated cut** (4:22) was approved by the owner as the final cut, rendered from `93c6fa9`. Its files are kept apart in `renders/video/journey/final/`, because the speech model does not repeat itself: rebuilt with `voice ollama` at `f7cdacc`, 24 of the 33 lines came out up to 0.8 seconds longer or shorter, the cut ran 0.13 seconds longer, and two chapter times moved by a second. The words, the voice and the pictures are the same. The owner chose to upload the approved cut, from `final/`. Its 33 spoken lines are kept in `renders/video/journey/narration/`, and it rebuilds from them byte for byte: put back the files of `docs/video/journey/` from `93c6fa9` for one run (`git restore --source=93c6fa9 --staged --worktree docs/video/journey`), run the one command, then `git restore --source=HEAD --staged --worktree docs/video/journey`. `--keep` would replace `final/`, so move this cut out of it first.
- **The script** was approved as it stood, before the first cut, and so were the title and the thumbnail's words. The first draft was a JSON scene list; it became `journey.video` when the guide video's tool could be used, with the same captions.

## The pitch, in review

`pitch.video` is the journey told again as a two-minute pitch for the studio, asked for by the owner on 18 December 2026: the pain, the answer, the product, why its making can be trusted, the close. He approved its script and storyboard that day, and then the narration, the title and the thumbnail. One line was spoken again after that, the one about sizes: it said macOS leaves some sizes off its own list, and what was recorded is only that the list macOS gives apps leaves them out. The other 16 lines are the approved ones, kept in `renders/video/pitch/approved-narration/`. It is meant for YouTube, and takes the place of the journey once he approves the cut. `scripts/video/make-video docs/video/journey/pitch.video` makes it, into `renders/video/pitch/`.

- **The look** is the studio site's: paper and night, teal, and its three typefaces (Space Grotesk, Inter, JetBrains Mono), read from their files for the run. The fonts are in `fonts/`, with their licences (SIL Open Font License 1.1) and a [README](fonts/README.md) that says where each file came from, downloaded with the owner's yes on 18 December 2026 and not installed on the Mac: Space Grotesk 2.0.0 (github.com/floriankarsten/space-grotesk), Inter 4.1 (github.com/rsms/inter) and JetBrains Mono 2.304 (github.com/JetBrains/JetBrainsMono). The light scenes are drawings in `pitch/`, full frame; the dark ones are the app's renders.
- **The name** is written "16xBrains", as the site writes it. The earlier cuts wrote "16X Brains".
- **The claims** are in [sources.md](sources.md), under "The pitch".
