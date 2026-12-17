# The journey video

How Display 16X was built, told from the development side, for the 16X Brains channel. At most five minutes, 16:9, captions only: no voice and no music. The maintainer is not named or shown; the studio is credited as "16X Brains" with 16xbrains.com.

| File | What it holds |
|---|---|
| `scenes.json` | The scene list: every scene in order, its seconds, what is on screen and the caption. This is the script. |
| `sources.md` | One line per claim the video makes, with the file line or command that shows it. Every scene names its claims. |
| `diagrams/*.svg` | The drawn diagrams of how the work was organised. Pictures of the app are never drawn: they come from `scripts/render-surfaces.sh`, which renders the app from made-up monitors. |
| `youtube.md` | The title and the description with chapter times, for the upload. |
| `thumbnail.svg` | The YouTube thumbnail, 1280 × 720, without the app's panel, which is laid over it after rasterising (the file says where). |

## Decided by the owner, 18 December 2026

- **Story:** "Agents do the typing. We own the decisions." How the work was run and kept honest, with the faults the record states plainly.
- **Words:** captions only. No voice, no music.
- **The maintainer** is not named or shown, and is called "the maintainer at 16X Brains", as the README says it.
- **The studio** is credited as "16X Brains" with 16xbrains.com, at the start and on the end card. No logo.
- **The repository's address** goes in the YouTube description only, not on screen.
- **The script** in `scenes.json` was approved as it stands, before the first cut.
- **The title and the thumbnail** were approved as drafted (`youtube.md`, `thumbnail.svg`).

The diagrams are drawn for macOS's own SVG renderer, which `sips -s format png` uses: attributes only, no stylesheet, no arrow markers, and fonts named in full (Avenir Next Medium, Avenir Next Demi Bold, Avenir Next Heavy). Content stays above y 860 of 1080, because the caption goes below it.

The video is built from these files by the video tooling under `scripts/video/`; every output goes under the ignored `renders/`, and no video file is committed.

## Changing it

- **A caption or a duration:** edit the scene in `scenes.json`. If the caption states a fact, check its line in `sources.md`, and add one if the fact is new.
- **A number:** take it again with the command in `sources.md`, and change the scene and the sources line together.
