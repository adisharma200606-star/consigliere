# The demo film

`kinetic.html` is the whole 36-second walkthrough (`../demo.mp4`, `../demo.gif`), made with Adi's product-film kit (Route C, kinetic style): every frame is drawn from the time alone by `window.seek(t)`, so the same frame always comes out the same. The engine at the top of the page is the kit's, unchanged; everything under "the film: Consigliere" is this film.

What is on screen is the app's own UI, redrawn at twice its size from its Swift views: the box (`InputScreen`), the music player (`MusicScreen`), the jobs list (`JobsScreen`), his head in the menu bar (`MenuBarHead`). Its colours and fonts (#A9BBD6, Helvetica Neue, IBM Plex Mono) come from `Theme.swift` and `Config.swift`. Every name, song, playlist and job in it is made up.

To render it again:

```bash
bash ~/Code/product-film/product-film/templates/new-film.sh walkthrough ~/films/consigliere   # once
cp kinetic.html logo.png dragon_idle_0.png ~/Code/consigliere/App/Consigliere/Resources/fonts/IBMPlexMono-{Regular,Medium}.ttf ~/films/consigliere/
cd ~/films/consigliere
PAGE=kinetic.html node previewq.js look.jpg "beat=K@12.4"          # one frame to check
for r in 0:546 546:1092 1092:1638 1638:2184; do node render.js plan-K.json K:$r & done; wait
node audit.js plan-K.json                                         # stuck pointers, one-frame jumps
bash assemble.sh plan-K.json                                      # film-K.mp4 (1080p60), poster, contact sheet
ffmpeg -i film-K.mp4 -vf "fps=15,scale=880:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" demo.gif
```

Pacing lives in one line, `DUR` (the length of each shot); the shots are G0 to G8.
