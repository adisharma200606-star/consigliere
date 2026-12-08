# The demo film

`film.html` is the whole 27-second walkthrough as one web page: every element's position is a function of time (`seek(t)`), so each frame comes out the same every time. `render.js` steps through it with Playwright at 30 frames a second and saves PNGs; ffmpeg turns those into `../demo.mp4` and `../demo.gif`.

```bash
npm i playwright-core        # and a Chromium from `npx playwright install chromium`
node render.js stills 4.8 11.8   # single frames to check
node render.js frames            # all 810 frames into frames/
ffmpeg -framerate 30 -i frames/f%04d.png -c:v libx264 -crf 18 -pix_fmt yuv420p -movflags +faststart ../demo.mp4
ffmpeg -i ../demo.mp4 -vf "fps=15,scale=880:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=160:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" ../demo.gif
```

It needs `logo.png` (copy of `../logo.png`) and `dragon.png` (the bundled dragon, `App/Consigliere/Resources/character/dragon_idle_0.png`) beside it. The browser path in `render.js` points at Playwright's cached Chromium on Adi's Mac; change it for another machine. Everything shown is made up: no real playlists, jobs or accounts.
