# The journey video

How Display 16X was built, told from the development side, for the 16X Brains channel. At most five minutes, 16:9, captions only: no voice and no music. The maintainer is not named or shown; the studio is credited as "16X Brains" with 16xbrains.com.

```sh
scripts/video/make-video docs/video/journey/journey.video
```

That one command draws the app if its renders are missing, converts the diagrams, and writes everything into `renders/video/journey/`, which git ignores: `journey.mp4`, `journey.srt` (the captions, for the upload), `journey-description.txt` (title and description with chapter times), `journey-thumbnail.png`, `journey-storyboard.png` and `journey-script.txt`. Add `--fresh` after an interface change. The tool and its options are in [scripts/video/README.md](../../../scripts/video/README.md).

| File | What it holds |
|---|---|
| `journey.video` | The scene list: every scene in order, what is on screen, the headline and the captions. This is the script. Each scene names its claims in a comment. |
| `journey.description` | The title and the description for YouTube; the tool fills in the chapter times and the length. |
| `sources.md` | One line per claim the video makes, with the file line or command that shows it. |
| `diagrams/*.svg` | The drawn diagrams of how the work was organised. Pictures of the app are never drawn: they are renders of the app from made-up monitors. |
| `thumbnail.svg` | The thumbnail's background, approved by the owner; the tool lays the app's panel over it. |

The diagrams take the whole frame: 1920 × 1080 points at two pixels a point (`width="3840" height="2160" viewBox="0 0 1920 1080"`), with no background of their own and their content above y 860, where the captions begin. The tool draws them with WebKit; they are kept to attributes and fonts named in full (Avenir Next Medium, Demi Bold, Heavy), so `sips -s format png` previews them exactly.

## Changing it

- **A caption or a headline:** edit the scene in `journey.video`. If it states a fact, check its line in `sources.md`, and add one if the fact is new. Run the command with `--storyboard` to see every scene without rendering the video.
- **A number:** take it again with the command in `sources.md`, and change the scene and the sources line together.

## Decided by the owner, 18 December 2026

- **Story:** "Agents do the typing. We own the decisions." How the work was run and kept honest, with the faults the record states plainly.
- **Words:** captions only. No voice, no music.
- **The maintainer** is not named or shown, and is called "the maintainer at 16X Brains", as the README says it.
- **The studio** is credited as "16X Brains" with 16xbrains.com, at the start and on the end card. No logo.
- **The repository's address** goes in the YouTube description only, not on screen.
- **The script** was approved as it stood, before the first cut, and so were the title and the thumbnail's words. The first draft was a JSON scene list; it became `journey.video` when the guide video's tool could be used, with the same captions.
