# Videos of the app

`make-video` turns a scene list into a video. Every picture of the app in it is drawn by the
render harness from made-up monitors, as the guide's pictures are: nothing is recorded from a
screen, no display is touched, and no copy of the app is started. Motion comes from
successive renders, such as a bar being dragged, and from moves and fades between renders.

```sh
scripts/video/make-video docs/video/guide/guide.video                # the video and everything with it
scripts/video/make-video docs/video/guide/guide.video --storyboard   # everything but the video
scripts/video/make-video docs/video/guide/guide.video --from 58 --until 95   # part of it, for a quick look
scripts/video/make-video docs/video/guide/guide.video --still 12,60    # single frames at full size, as PNGs
scripts/video/make-video docs/video/guide/guide.video --fresh        # draw the app again first
```

After the interface changes (a new skin, a new control), run it with `--fresh`: the video is
rendered again, not made again. Then look at the storyboard. A `focus` rectangle may need a
new number if a surface moved.

## What it writes

Into `renders/video/NAME/`, which git ignores:

| File | What it is |
|---|---|
| `NAME.mp4` | The video: H.264, 30 frames a second, AAC sound when there is a voice |
| `NAME.srt` | Captions, timed, for uploading |
| `NAME-description.txt` | The title and description, from `NAME.description` next to the scene list, with `{chapters}` and `{duration}` filled in |
| `NAME-thumbnail.png` | 1280 × 720, or 1080 × 1920 for a vertical video |
| `NAME-storyboard.png` | One frame of each scene with its start, length and narration |
| `NAME-script.txt` | The narration, numbered, with each scene's time: the text to read when recording a voice |
| `NAME-still-SECONDS.png` | With `--still`: the frame at that time |
| `voice/` | Each line of narration as spoken, kept so an unchanged line is not spoken again |

The app's renders are kept in `renders/video/app/` (three pixels a point, nothing behind the
surfaces) and drawn when missing or with `--fresh`. That takes about three minutes.

## The scene list

Plain text, one instruction a line. `#` starts a comment. Paths are relative to the repository. Settings come first; then each
scene starts with `title`, `show`, `play` or `card`, and the lines after it belong to it.

| Settings | |
|---|---|
| `size 1920x1080` | Frame size; `1080x1920` makes a vertical video |
| `look dark` | `light` or `dark`: the renders and the background |
| `brand Display 16X` | The name in the corner; its last word takes the accent color |
| `voice none` | Captions only, timed for reading |
| `voice say NAME [RATE]` | A macOS voice, as `say -v NAME` (for drafts: see below) |
| `voice files FOLDER` | Recordings, `01.m4a`, `02.m4a` and on, one per line of narration, numbered as in `NAME-script.txt` |
| `captions burn` | Captions drawn on the video; `file` leaves them to the `.srt` |
| `pronounce WRITTEN = SPOKEN` | How the voice says a word; captions keep the written word |
| `thumbnail PICTURE [X Y W H] \| TEXT` | The thumbnail: a render, the part of it to show, and words |
| `thumbnail-background FILE` | A picture behind the thumbnail |

| Scenes | |
|---|---|
| `chapter NAME` | The next scene starts a chapter, for the description's chapter times; its name is shown small above the headline until the next chapter |
| `title TEXT \| SUBTITLE` | A title card with the app's icon |
| `show PICTURE [PICTURE …]` | Renders of the app by id; several follow each other in the scene. `ID@light` or `ID@dark` overrides the look |
| | A picture may also be a drawn file, such as a diagram: a path from the repository's root ending in `.png` or `.svg`, at two pixels a point. `sips` converts an SVG into `renders/video/NAME/pictures/` and keeps its transparency |
| `play MOTION [FPS]` | A run of renders, such as `brightness-drag`, played once (24 a second unless given) |
| `card` | A scene with words only |
| `focus X Y W H` | The part of the picture to fill the frame with, in points of the render. A second `focus` moves there during the scene; with one, the picture moves in slowly |
| `head TEXT` | The headline. `*words*` take the accent color |
| `line TEXT` | A line of smaller text under the headline |
| `code TEXT` | A line in a Terminal-style block |
| `say TEXT` | One line of narration, spoken or shown as captions |
| `hold SECONDS` | The scene lasts at least this long |
| `note TEXT` | A stamp on the frame, for what is still to be checked |

Picture ids are the renders' ids: `renders/video/app/surfaces/index.json` lists them, and
`renders/video/app/surfaces/sheets/` shows them. Motions are in `Tests/Display16XAppTests/MotionCatalog.swift`;
add one there when a video needs a new movement.

## The voice

The macOS license allows its system voices only for personal, non-commercial use, and rules out
publishing them. Use `voice say` for drafts and timing only. A published video uses `voice none`
or `voice files` with a real recording.
