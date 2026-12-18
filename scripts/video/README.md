# Videos of the app

`make-video` turns a scene list into a video. Every picture of the app in it is drawn by the
render harness from made-up monitors, as the guide's pictures are: nothing is recorded from a
screen, no display is touched, and no copy of the app is started. Motion comes from
successive renders, such as a bar being dragged, and from moves and fades between renders.

```sh
scripts/video/make-video docs/video/guide/guide.video                # the video and everything with it
scripts/video/make-video docs/video/guide/guide.video --storyboard   # everything but the video
scripts/video/make-video docs/video/guide/guide.video --draft        # the same before new lines are spoken
scripts/video/make-video docs/video/guide/guide.video --from 58 --until 95   # part of it, for a quick look
scripts/video/make-video docs/video/guide/guide.video --still 12,60    # single frames at full size, as PNGs
scripts/video/make-video docs/video/guide/guide.video --fresh        # draw the app again first
scripts/video/make-video docs/video/guide/guide.video --keep         # the video, then kept in final/
```

`--draft` is for a changed script: nothing is spoken, a line without a kept take is timed by its
length, and the script and the storyboard mark it NEW, so the words can be agreed on first.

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

`--keep` copies a finished video and everything made with it (captions, description, thumbnail,
storyboard, script, and the spoken lines in `voice/`) into `renders/video/NAME/final/`, with a
`SHA256SUMS`. A voice from a model gives a new take each time a line is spoken, so the kept cut's
chapter times belong to its own `voice/`: to rebuild that cut, copy `final/voice/` back to
`renders/video/NAME/voice/` first.

The app's renders are kept in `renders/video/app/` (three pixels a point, nothing behind the
surfaces) and drawn when missing or with `--fresh`. That takes about three minutes.

## The scene list

Plain text, one instruction a line. `#` starts a comment. Paths are relative to the repository.
Settings come first; then each scene starts with one of the words in the second table (`title`,
`show`, `row`, `play`, `card`, `quote`, `number`, `fault`, `end`), and the lines after it belong to it.

| Settings | |
|---|---|
| `size 1920x1080` | Frame size; `1080x1920` makes a vertical video |
| `look dark` | `light` or `dark`: the renders and the background |
| `brand Display 16X` | The name in the corner; its last word takes the accent color |
| `voice none` | Captions only, timed for reading |
| `voice say NAME [RATE]` | A macOS voice, as `say -v NAME` (for drafts: see below) |
| `voice files FOLDER` | Recordings, `01.m4a`, `02.m4a` and on, one per line of narration, numbered as in `NAME-script.txt` |
| `voice ollama MODEL:TAG [VOICE]` | A speech model in the Ollama running on this Mac, such as `voice ollama phonon:31m-en` (see below) |
| `captions burn` | Captions drawn on the video; `file` leaves them to the `.srt` |
| `pronounce WRITTEN = SPOKEN` | How the voice says a word; captions keep the written word |
| `thumbnail PICTURE [X Y W H] [at X Y WIDTH] [\| TEXT]` | The thumbnail: a render and the part of it to show, beside the words, or placed exactly with `at` (pixels of the thumbnail) |
| `thumbnail-background FILE` | A picture behind the thumbnail, such as an SVG drawn for it |
| `fade SECONDS` | The crossfade between scenes; 0.4 unless given |
| `color NAME #RRGGBB` | The look: `background` (one color, or two for a gradient), `glow` (`#00000000` for none), `surface`, `line`, `text`, `muted`, `accent`, `fault`, `caption` (the band behind captions). Eight digits give an alpha |
| `font-file FILE` | A font from the repository, `.ttf` or `.otf`, one line a file; its family can then be named below and in the SVGs (see below) |
| `font FAMILY` | The family for all words, such as `Avenir Next`; the system font when there is none by that name |
| `font-headline`, `font-text`, `font-label FAMILY [WEIGHT]` | The family, and a weight from 100 to 900, for one role, over `font` (see below) |
| `background-picture FILE` | A picture behind every scene, in place of the background colors and the glow, such as a fine grid in an SVG: 3840 × 2160 pixels, or 2160 × 3840 for a vertical video |
| `icon FILE` | The icon on title cards, the thumbnail and beside `brand`; `none` for none. The app's icon unless given |

| Scenes | |
|---|---|
| `chapter NAME` | The next scene starts a chapter, for the description's chapter times; its name is shown small above the headline until the next chapter |
| `title TEXT \| SUBTITLE` | A title card, with the icon |
| `show PICTURE [PICTURE …]` | Pictures that follow each other in the scene: a render by id (`ID@light` or `ID@dark` overrides the look), or a file in the repository, such as a diagram (see below). With a headline the picture sits beside it; without, it takes the frame |
| `row PICTURE [PICTURE PICTURE]` | One to three pictures side by side |
| `play MOTION [FPS]` | A run of renders, such as `brightness-drag`, played once (24 a second unless given) |
| `card` | Words only: a headline, with `kicker`, `line` and `code` |
| `quote LABEL \| TEXT` | A sentence from a file, with its label above it |
| `number` | One to three `figure` lines: one large, or three side by side |
| `fault DATE \| HEADING` | A dated fault, with `line`s under the heading, beside a bar in the `fault` color |
| `end TEXT \| STUDIO \| ADDRESS \| FOOTER` | The end card |
| `focus X Y W H` | The part of the picture to fill the frame with, in points of the render. A second `focus` moves there during the scene; with one, the picture moves in slowly |
| `head TEXT` | The headline. `*words*` take the accent color |
| `line TEXT` | A line of smaller text under the headline |
| `code TEXT` | A line in a Terminal-style block |
| `kicker TEXT` | Small words above the headline, title, quote or figures, in place of the chapter's name |
| `figure VALUE \| LABEL` | A figure of a `number` scene |
| `say TEXT` | One line of narration, spoken or shown as captions, timed for itself |
| `caption TEXT` | A caption for the whole scene, two lines at most, in the band at the foot |
| `seconds N` | The scene lasts exactly this long |
| `hold SECONDS` | The scene lasts at least this long |
| `note TEXT` | A stamp on the frame, for what is still to be checked |

### Pictures from files

A scene names a file by its path from the repository, such as
`show docs/video/journey/diagrams/engine.svg`. It must end in `.svg`, `.png`, `.jpg` or `.jpeg`,
lie inside the repository, and be tracked by git (added is enough). Anything else stops the
run with the reason.

- **Size, in pixels at two a point:** beside a headline the picture fills 980 × 790 points, so
  draw 1960 × 1580 pixels; an SVG does this with `width="1960" height="1580" viewBox="0 0 980 790"`.
  Without a headline the picture takes the frame: 3840 × 2160 pixels (viewBox `0 0 1920 1080`)
  fills it; keep the content above y 860 of 1080 when captions are burnt in. `focus` rectangles
  are in points, which is the viewBox above.
- **SVG** is drawn by WebKit, in the tool's own process, at the pixels its `width` and `height`
  give, on a transparent page, once: the PNG is kept in `renders/video/NAME/pictures/` and drawn
  again when the SVG changes. An SVG drawn for `sips -s format png` comes out the same (checked
  on the journey's diagrams), so `sips` is a fair preview; the kept PNG is the exact one. On top of that it may use a `<style>`
  sheet, classes and `style` attributes, the system font (`font-family: system-ui` or
  `-apple-system`) with `font-weight`, fonts by family or full name (`Helvetica`, `Avenir Next`,
  `Avenir Next Demi Bold`) or from a `font-file`, `fill` on a `tspan`, and markers. It may not load
  anything outside itself: an `<image>` that names a file, a web font, a link. A family named
  `SF Pro Display` is not found; use `system-ui`. Leave out a background to let the video's show.
- **PNG and JPEG** are drawn as they are, at two pixels a point.

### Fonts

A scene list can bring its own fonts and give each role a family:

```
font-file docs/video/journey/fonts/SpaceGrotesk.ttf
font-file docs/video/journey/fonts/InterVariable.ttf
font-headline Space Grotesk
font-text Inter Variable 400
```

- **The file** must lie in the repository and be tracked by git, as a picture must. It is read for
  that run only: the tool downloads nothing, installs nothing, and no other app sees the font.
- **The family** is the name inside the file, which can differ from the file's (`InterVariable.ttf`
  holds `Inter Variable`). A family in no `font-file` and not installed gives a warning and the
  system font.
- **The roles:** `font-headline` is for titles, headlines, figures, the brand and the thumbnail's
  words; `font-label` for the small words above a headline or a quote, dates, stamps and the end
  card's address; `font-text` for everything else. Code stays in the system's monospaced font.
- **The weight** named is the weight drawn, for all words of that role; any from the lightest to the
  heaviest of a variable font, or one a fixed font has. A weight the family does not have stops the
  run and lists the ones it has. Without a weight, words keep the tool's
  own: headlines bold, figures heavier, text medium.
- **In an SVG,** name the family as usual (`font-family: 'Space Grotesk'; font-weight: 700`). The tool
  puts the files the SVG names into the page WebKit draws, because WebKit does not see a font that
  only the tool has loaded. `sips` and a browser do not have the font, so there the SVG shows its
  fallback; the kept PNG in `renders/video/NAME/pictures/` is the exact one.
- **The licence of a font file is yours to check,** as for a voice model: whether it may stand in a
  public repository and be drawn in a published video. Keep the licence beside the file.

`scripts/video/example.video` uses every kind of scene, with `example-diagram.svg`:
`scripts/video/make-video scripts/video/example.video --storyboard` is the quick check that
the tooling still draws them all.

A scene's length is its `seconds`, or else the time its narration needs, at least `hold`. Every
`say` and `caption` goes into the `.srt`.

Picture ids are the renders' ids: `renders/video/app/surfaces/index.json` lists them, and
`renders/video/app/surfaces/sheets/` shows them. Motions are in `Tests/Display16XAppTests/MotionCatalog.swift`;
add one there when a video needs a new movement.

## The voice

The macOS license allows its system voices only for personal, non-commercial use, and rules out
publishing them. Use `voice say` for drafts and timing only.

`voice ollama MODEL:TAG [VOICE]` speaks each `say` line through a speech model in Ollama, as
`ollama run MODEL [--voice VOICE] -- TEXT < /dev/null`, with the `pronounce` lines applied. The
empty input matters: `ollama run` reads its standard input when that is not a terminal, and
waits for it to end, so a run started with an input that stays open waits for ever.

- **Name the model by its exact tag**, as `ollama list` shows it, such as `phonon:31m-en`; never
  `latest` or a bare name. `ollama show MODEL` lists its voices under Voices; leave VOICE out for
  the model's default.
- **Each line is spoken once.** The clip is kept in `renders/video/NAME/voice/` under a key made
  of the model, the voice and the spoken text, so a changed line is spoken again and nothing else
  is. A run whose lines are all kept does not ask Ollama at all.
- **The tool never downloads and never starts anything.** It asks the Ollama server that is
  already running (at `OLLAMA_HOST`, or 127.0.0.1:11434) before the first line it has to speak,
  and stops with one sentence when Ollama is not running, has no such model, the model does not
  speak, or the voice is not one of its voices. Starting Ollama and pulling a model are the
  scene list author's steps.
- **Each line has 60 seconds.** With the model loaded, the longest line measured (399 letters,
  24 s of speech) took under half a second; the rest is room for Ollama to load the model. A line
  that runs out of time is stopped and tried once more, with a warning; a second time, the run
  stops with a sentence that names the line. A clip is written under a temporary name and moved
  into `voice/` only when it is complete, so a stopped line leaves nothing there.
- **The licence is the author's to check.** The tool does not judge a model's licence. Before a
  voice goes into a published video, read `ollama show MODEL --license` and the model's card, and
  make sure they allow publishing, as with the system voices above.
- **Say that the voice is synthetic** in the video's description (in its `.description`), as
  model cards ask.

A published video uses `voice none`, `voice files` with a real recording, or `voice ollama` with a
model whose licence allows it.
