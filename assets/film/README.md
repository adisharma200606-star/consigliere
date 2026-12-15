# The launch film

The 89-second film (`../demo.mp4`; `../demo.gif` is 30 seconds of its product half) is two pieces made with Adi's product-film kit. Every frame is drawn from the time alone by `window.seek(t)`, so the same frame always comes out the same.

- `coldopen.html` (18 s): the door opens on him standing in the doorway with his briefcase; he walks in, puts it down (thud), hears "YouTube… cute cats." through the window, jumps, turns to us, rolls his eyes and says "Ahh… not again.", and the window becomes the MacBook notch. He is the noir gangster (mascot option B): the same SVG rig parts as his model sheet, posed on every frame, with captions on both lines.
- `kinetic.html`: the walkthrough, in the kit's kinetic style. On screen is the app's own UI, redrawn from its Swift views (the box, the music player, the jobs list, Settings, his head in the menu bar), in its colours and fonts from `Theme.swift` and `Config.swift`. Every name, song, job and page in it is made up. It runs 71.4 s; `cues-K.json` holds its sounds and `cues-K-voice.json` his four lines.
- `cues-O.json`, `cues-K.json`: when each sound and spoken line happens. `mix.js` turns them into the soundtrack: the app's own sounds, effects synthesised with ffmpeg (nothing to license), a quiet music bed ducked under the voices, and the spoken lines from recordings in `audio/recorded/<who>-<n>` (his lines in the app's own voice, the voice it speaks with every day). macOS `say` is only a fallback for a line with no recording.

To render it again (in `~/films/consigliere-launch`, which has the recordings, the music bed and the walkthrough's voice cues):

```bash
node render.js plan-O.json && node render.js plan-K.json   # frames → segments (split ranges across workers to go faster)
node audit.js plan-O.json && node audit.js plan-K.json     # stuck pointers, one-frame jumps, stateful seeks
bash assemble.sh plan-O.json && bash assemble.sh plan-K.json
MUSIC=audio/music/pad.wav node audio/mix.js 89.433333 final/soundtrack-cut2.wav cues-O.json@0 cues-K.json@18 cues-K-voice.json@18
ffmpeg -i film-O_master.mp4 -i film-K_master.mp4 -i final/soundtrack-cut2.wav \
  -filter_complex "[0:v][1:v]concat=n=2:v=1:a=0,format=yuv420p[v]" -map "[v]" -map 2:a \
  -c:v libx264 -crf 18 -c:a aac -b:a 192k -movflags +faststart final/consigliere-launch-cut2.mp4
```
