# The launch film

The 89-second film (`../demo.mp4`; `../demo.gif` is the first 30 seconds of its product half) is two pieces made with Adi's product-film kit. Every frame is drawn from the time alone by `window.seek(t)`, so the same frame always comes out the same. This is cut 3.

- `coldopen.html` (18 s): the door opens on him standing in the doorway with his briefcase; he walks in, puts it down (thud), hears "YouTube… cute cats." through the window, jumps, turns to us, rolls his eyes and says "Ahh… not again.", and the window becomes the MacBook notch. He is the noir gangster (mascot option B): the same SVG rig parts as his model sheet, posed on every frame, with captions on both lines.
- `kinetic.html`: the walkthrough, in the kit's kinetic style. On screen is the app's own UI, redrawn from its Swift views (the box, the music player, the jobs list, Settings, his head in the menu bar), in its colours and fonts from `Theme.swift` and `Config.swift`. Every name, song, job and page in it is made up. It runs 71.4 s; `cues-K.json` holds its sounds and `cues-K-voice.json` his four lines. Since cut 3, every hand-off between beats is a soft crossfade (no whip pans, no motion blur, no zoom stacked on a move), camera moves happen one at a time, and the notch opens on a spring like the real one (DynamicNotchKit's `.bouncy(duration: 0.4)`).
- `cues-O.json`, `cues-K.json`: when each sound and spoken line happens. `mix.js` turns them into the soundtrack: the app's own sounds, effects synthesised with ffmpeg (nothing to license), the music ducked under the voices, and the spoken lines from recordings in `audio/recorded/<who>-<n>`. His lines are in the app's own voice (Alice, it-IT, the voice it speaks with every day). The window line ("YouTube… cute cats.") is macOS's Siri voice Martha (en-GB, a neural voice), rendered with `AVSpeechSynthesizer`. macOS `say` is only a fallback for a line with no recording.

## Music

**Music: Jazz Lofi by aurec (Pixabay, id 587555), Pixabay Content License.**
Free for commercial use, no credit required; the credit is given here anyway. The track is 166 s; the film uses its first 84 s: it comes in at 0:05 under the cold open (its soft intro), its drums and bass land on 0:18, the first frame of the walkthrough, and it fades out over the end card. It sits about 8 dB under the voices and is ducked a further 5 to 12 dB while anyone speaks (14 to 21 dB under each line).

## Render it again

In `~/films/consigliere-launch`, which has the recordings, the music and the scripts:

```bash
node render.js plan-O.json && node render.js plan-K.json   # frames (split ranges across workers to go faster)
node audit.js plan-O.json && node audit.js plan-K.json     # stuck pointers, one-frame jumps, stateful seeks
bash assemble.sh plan-O.json && bash assemble.sh plan-K.json
bash audio/mix-cut3.sh       # music bed (start point and fades at the top of the script) + mix.js + loudness to -17 LUFS
bash tools/cut3-final.sh     # picture + sound -> final/consigliere-launch-cut3.mp4, demo-cut3.mp4, demo-cut3.gif
```

To try another track, change `MUSIC_FILE` (and `MUSIC_START`, the fades) at the top of `audio/mix-cut3.sh`, or pass them in: `MUSIC_FILE=audio/music/<name>/<file> MUSIC_START=<s> bash audio/mix-cut3.sh`, then `bash tools/cut3-final.sh`.
