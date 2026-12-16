# Announcement video for Simple OS 2.0 "Rigi"

A 36-second teaser in two formats (1920x1080 and 1080x1920, 30 fps, no sound). It shows the Rigi night scene of the
2.0 wallpaper: the camera comes down from the sky, the train arrives, the logo follows. Design and reasons:
[DESIGN.md](DESIGN.md).

The finished videos are in `docs/`: `simple-os-2.0-rigi-landscape.mp4` and `simple-os-2.0-rigi-portrait.mp4`.

## Render

Needs Node with Playwright (Chromium), ffmpeg and the DejaVu Sans fonts.

    node render.js landscape      # out/simple-os-2.0-rigi-landscape.mp4
    node render.js portrait       # out/simple-os-2.0-rigi-portrait.mp4

About five minutes each. `out/` is not committed; copy a new render to `docs/` to replace the published videos.

To look at it without rendering, open `index.html` in Chromium (`?format=portrait` for the portrait version,
`&t=20` for the frame at 20 seconds).

## Files

| File | What it does |
|---|---|
| `export_scene.py` | writes `scene-data.js`: the ridges and stars of the wallpaper, with the generator code and seeds of `make_wallpaper` in `tools/gen_branding.py` |
| `scene.js` | draws the scene on a canvas – a port of `make_wallpaper` (night) |
| `film.js` | the timeline: camera, train, texts, logo, for both formats |
| `render.js` | steps through the frames and pipes them to ffmpeg |
| `shot.js` | single frames for checking: `node shot.js <folder> landscape 12 20.5 33` |
| `check_scene.py` | compares the plain scene with `docs/rigi-moon-night.webp`: `node shot.js /tmp/x landscape still && python3 check_scene.py /tmp/x/landscape-still.png` |

## When the wallpaper changes

`scene.js` is a copy of the drawing in `gen_branding.py`, not a link to it. After a change of the wallpaper: carry
the change over, run `export_scene.py` and `check_scene.py`, render again.

## Sound

The video has no audio track. Add music with, for example:

    ffmpeg -i docs/simple-os-2.0-rigi-landscape.mp4 -i music.mp3 -c:v copy -c:a aac -shortest with-music.mp4
