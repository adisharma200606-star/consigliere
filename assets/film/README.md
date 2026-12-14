# The launch film

The 59-second film (`../demo.mp4`; `../demo.gif` is its product half) is two pieces made with Adi's product-film kit. Every frame is drawn from the time alone by `window.seek(t)`, so the same frame always comes out the same.

- `coldopen.html` (14 s): he comes home, puts his briefcase down, hears "YouTube… cute cats." through the window, sighs "Ahh… not again.", and the window becomes the MacBook notch. He is the logo, drawn as a full figure.
- `kinetic.html` (45 s): the walkthrough, in the kit's kinetic style. On screen is the app's own UI, redrawn from its Swift views (the box, the music player, the jobs list, Settings, his head in the menu bar), in its colours and fonts from `Theme.swift` and `Config.swift`. Every name, song, job and page in it is made up.
- `cues-O.json`, `cues-K.json`: when each sound and spoken line happens. `mix.js` turns them into the soundtrack: the app's own sounds, effects synthesised with ffmpeg (nothing to license), and the lines spoken with macOS `say` (or a recording dropped in `audio/recorded/<who>-<n>.wav`).

To render it again:

```bash
bash ~/Code/product-film/product-film/templates/new-film.sh walkthrough ~/films/consigliere-launch   # once
cp coldopen.html kinetic.html plan-O.json plan-K.json cues-*.json ../logo.png ../logo.svg \
   ~/Code/consigliere/App/Consigliere/Resources/fonts/IBMPlexMono-{Regular,Medium}.ttf ~/films/consigliere-launch/
mkdir -p ~/films/consigliere-launch/audio && cp mix.js ~/films/consigliere-launch/audio/
cd ~/films/consigliere-launch
node render.js plan-O.json && node render.js plan-K.json   # frames → segments (split ranges across workers to go faster)
node audit.js plan-K.json                                  # stuck pointers, one-frame jumps
bash assemble.sh plan-O.json && bash assemble.sh plan-K.json
node audio/mix.js 59 soundtrack.wav cues-O.json@0 cues-K.json@14   # needs the effects in audio/sfx (see mix.js)
ffmpeg -i film-O_master.mp4 -i film-K_master.mp4 -i soundtrack.wav \
  -filter_complex "[0:v][1:v]concat=n=2:v=1:a=0,format=yuv420p[v]" -map "[v]" -map 2:a \
  -c:v libx264 -crf 18 -c:a aac -movflags +faststart consigliere-launch.mp4
```
