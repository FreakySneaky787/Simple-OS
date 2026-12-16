# Announcement video for Simple OS 2.0 "Rigi" – design

Date: 2026-12-16. Status: approved 2026-12-16, built (`tools/announcement-video/`).

## Intent

A short teaser that announces Simple OS 2.0 "Rigi" and builds anticipation. It is published after 1.2.3 is released.
It reaches existing users and, through the portrait version on social media, people who do not know Simple OS yet.

## Goals

- Say that 2.0 "Rigi" is coming and is planned for spring 2027.
- Show the two things that make 2.0 exciting: the Rigi look and the new base (Debian 13).
- Two files: landscape 1920x1080 and portrait 1080x1920, each about 36 seconds, English text.

## Non-goals

- No feature overview, no tutorial.
- No sound or music (added later by the maintainer; the timing leaves room for it).
- 30 frames per second, H.264, yuv420p.
- No day variant of the wallpaper.

## Anti-goals (the video fails if it does this)

- Promising features that 2.0 does not bring (ROADMAP: "the new base and nothing that is not needed for it").
- A fixed date. The text says "Planned for spring 2027" (ROADMAP: a target, not a promise).
- Showing the edited 1.x screenshots as if they were 2.0. They are left out completely.
- Claims that are not checked yet ("faster", support dates).

## Storyboard

| Time | Picture | Text |
|---|---|---|
| 0–10 s | Dark. Stars, then the moon. The camera comes down from the sky to the Alps, the lake and the track. | none |
| 10–15 s | The whole scene, still. | "Simple OS" then "A fast, calm Linux desktop." |
| 15–22 s | The train comes in from the right and slows down until it stands. | "A new base. Debian 13." then "A new look." |
| 22–29 s | The scene dims behind the logo. The lifebuoy turns in and becomes the "O" of the SOS logo. | "Simple OS 2.0 Rigi" |
| 29–36 s | Logo stays, then fades to black. | "Planned for spring 2027" then "Keep it Simple." |

As built (changed from the first draft): the track of the wallpaper runs out of the picture on the right, so the
train cannot be seen as "two small lights far away" – it enters at the right edge. The opening is a camera move
instead of the land fading in, so nothing appears that was not there.

"A new base." and "A new look." are new lines; the rest comes from README, ROADMAP and RELEASE_NOTES on `trixie`.

## Avoiding the "AI look" (asked for by the maintainer, researched 2026-12-16)

What reports and practitioner lists name as typical, and what this video does instead. Most of these lists are
opinion pieces, not measured research; they are used as a checklist, not as proof.

| Typical | Here |
|---|---|
| Purple-to-blue gradients, glow and "aurora" backgrounds | Only the Rigi palette from `gen_branding.py`; the only glow is the one the wallpaper already has (moon, train lights) |
| "More of everything": more glow, shadow, motion, effects | One scene, one moving thing at a time, no particles, no lens flares, no camera shake. Added on purpose: a faint twinkle of the stars and a still grain (the wallpaper has grain too; it prevents color bands in the video) |
| Things that are physically wrong: reflections, objects that change between cuts | No cuts; the moon's path stays under the moon, the train keeps its shape and stays on the track and under the wire |
| Garbled lettering | Real type (DejaVu Sans), every text checked in the rendered frames |
| Copy tics: "not just X, but Y", groups of three, filler words, em dashes | Short plain lines taken from the project's own texts; no em dash, no group of three, no generic teaser line |
| Silent or sterile sound | Out of scope here; the maintainer adds music |

## Approaches

1. **Rebuild the scene as vector graphics in a web page, capture it frame by frame, encode with ffmpeg – chosen.**
   Smooth motion, clean type, both formats from one scene. Cost: it is a rebuild and must be compared with the
   original wallpaper.
2. Run `tools/gen_branding.py` once per frame. Exactly the original drawing, but about 2000 slow frames, awkward
   text animation, and changes to the branding script.
3. Pan and zoom over the finished wallpaper. Quick, but the train cannot arrive – the core of the teaser is lost.

The maintainer left the choice of the technique open; 1 is the builder's call.

## Decided by the maintainer

- A finished MP4, not only a storyboard.
- Landscape and portrait, about 30–40 seconds, English.
- Without the preview mock-ups of the interface.
- Published after 1.2.3, announcing spring 2027.

## Builder's calls

- Shapes and colors are taken from `make_wallpaper` and `make_lifebuoy` in `tools/gen_branding.py`:
  peach `#fab387`, stripes `#fe640b`, cream `#f5e0dc`. Font: DejaVu Sans, as in the logo.
- Portrait is a new arrangement of the same scene (moon high, train low), not a crop.
- 30 frames per second, H.264, yuv420p, no audio track.
- The source lives in `tools/announcement-video/`; the finished MP4 files are in `docs/` (asked for by the maintainer
  on 2026-12-16) and on the website.
- The lifebuoy turns once and comes to rest (matches the planned loading animation, #113).

## Left to the builder

Exact easing, star count, text positions and sizes; checked against the original wallpaper by eye.
