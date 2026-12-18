# The studio's pitch

A two-minute video for someone who might hire 16xBrains: the pain of text that never fits on an external display, the app that answers it, three reasons to trust how it was made, and an invitation to talk. 16:9, 1:55, narrated by a synthetic voice, with the captions in the `.srt` and no music.

```sh
scripts/video/make-video docs/video/journey/pitch.video
```

It writes everything into `renders/video/pitch/`, which git ignores: `pitch.mp4`, `pitch.srt` (the captions, for YouTube's CC menu), `pitch-description.txt` (title and description with chapter times), `pitch-thumbnail.png`, `pitch-storyboard.png` and `pitch-script.txt`. Add `--fresh` after an interface change. The tool and its options are in [scripts/video/README.md](../../../scripts/video/README.md).

The voice is `phonon:31m-en` (103 MB, Apache 2.0 by `ollama show phonon:31m-en --license` and its model card, which allows commercial use), spoken through the Ollama running on this Mac: start Ollama and `ollama pull phonon:31m-en` once, Ollama 0.40.9 or later on Apple silicon. Never `latest` or another phonon model: the 40M and multilingual ones are non-commercial. A spoken line is kept under `renders/video/pitch/voice/`, and a rebuild from the kept lines gives the same cut, byte for byte. Only a changed line is spoken again, and that is a new take.

| File | What it holds |
|---|---|
| `pitch.video` | The scene list, which is the script: every scene in order, what is on screen, and what the voice says. Each scene names its claims in a comment. |
| `pitch.description` | The title and the description for YouTube; the tool fills in the chapter times and the length. |
| `sources.md` | One line per claim the video makes, with the file line or page that shows it. |
| `pitch/*.svg` | The drawn scenes, full frame (3840 × 2160 pixels, viewBox 1920 × 1080), the dark background behind the app's renders (`night.svg`), and the thumbnail's background (`thumbnail.svg`). |
| `fonts/` | The three typefaces, with their licences and where each came from. |

Pictures of the app are never drawn: they are renders of the app from made-up monitors. A drawing of a monitor is marked "Illustration".

## Changing it

- **A line or a headline:** edit the scene in `pitch.video`. If it states a fact, check its line in `sources.md`, and add one if the fact is new. Run the command with `--draft` to see every scene and which lines would be spoken anew.
- **A drawing:** edit its SVG. The words in it are text, in the fonts of `fonts/`. A browser shows it without those fonts; the tool's `--still SECONDS` shows the real thing.

## Decided by the owner, 18 December 2026

- **A pitch, not a progress report.** No dates, counts, session names or release mechanics.
- **The script, the storyboard, the narration, the title, the thumbnail and the final cut** are approved. One line was changed after the narration was first approved, and he approved the cut with it: it no longer says that macOS leaves some sizes off its own list, because what was recorded is only that the list macOS gives apps leaves them out.
- **The look** is the studio site's: paper and night, teal, Space Grotesk, Inter and JetBrains Mono. The fonts are kept here and not installed on the Mac.
- **The studio's name** is written "16xBrains", as its site writes it. No logo.
- **The maintainer** is not named or shown.
- **The repository's address** is in the description only, not on screen.
- **The voice** is synthetic, and the description says so. macOS's own voices may not be published (its licence, section F).

The approved files are in `renders/video/pitch/final/`, with their checksums and their spoken lines.

## Before it

This folder first held a longer video about how the app was built. The owner approved a 4:22 cut of it, then asked for the pitch in its place. Its scene list and drawings are in the history: `93c6fa9` for the approved cut, `070017c` for the last version. The cut itself is in `renders/video/journey/final/`.
