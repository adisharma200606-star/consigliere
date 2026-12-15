// Builds the film's soundtrack from the cue files.
//   node audio/mix.js <total seconds> <out.wav> cues-O.json@0 cues-K.json@14
// Each cue file is placed at its offset. Voice cues use the recordings in audio/recorded/<who>-<n> (cut 2: the app's
// own voice); only a line with no recording falls back to macOS `say` (voices below). A voice cue's "gain" overrides
// the speaker's. sfx cues use audio/sfx/<name>.wav (synthesised) or the app's own sounds.
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const APP_SOUNDS = path.join(process.env.HOME, 'Code/consigliere/App/Consigliere/Resources/sounds');
const VOICES = {
  window: { voice: process.env.WINDOW_VOICE || 'Eddy (English (US))', rate: 170, gain: 1.0 },
  him: { voice: process.env.HIM_VOICE || 'Ralph', rate: 140, gain: 1.1 },
};
// Hand-recorded lines win over `say`: audio/recorded/<who>-<n>.wav or .m4a, n counting from 1 per speaker.
const RECORDED = path.join(__dirname, 'recorded');

const [total, out, ...specs] = process.argv.slice(2);
if (!total || !out || specs.length === 0) { console.error('usage: node audio/mix.js <seconds> <out.wav> cues.json@offset ...'); process.exit(1); }

const work = path.join(__dirname, 'work');
fs.mkdirSync(work, { recursive: true });

const inputs = [];   // [file, delaySeconds, gain]
const counts = {};
for (const spec of specs) {
  const [file, off] = spec.split('@');
  const cues = JSON.parse(fs.readFileSync(path.join(ROOT, file), 'utf8'));
  for (const cue of cues) {
    const at = Number(off || 0) + cue.t;
    if (cue.kind === 'voice') {
      const who = VOICES[cue.who] ? cue.who : 'him';
      counts[who] = (counts[who] || 0) + 1;
      const own = ['wav', 'm4a', 'aiff', 'mp3', 'caf'].map(e => path.join(RECORDED, `${who}-${counts[who]}.${e}`)).find(fs.existsSync);
      let clip = own;
      if (!clip) {
        clip = path.join(work, `${who}-${counts[who]}.aiff`);
        const v = VOICES[who];
        execFileSync('say', ['-v', v.voice, '-r', String(v.rate), '-o', clip, cue.text.replace(/…/g, '...')]);
      }
      inputs.push([clip, at, cue.gain || VOICES[who].gain, true]);   // a cue's own gain evens out recordings made at different levels
    } else if (cue.kind === 'sfx') {
      const own = path.join(__dirname, 'sfx', `${cue.name}.wav`);
      const app = path.join(APP_SOUNDS, `${cue.name}.wav`);
      const clip = fs.existsSync(own) ? own : fs.existsSync(app) ? app : null;
      if (!clip) { console.warn(`no sound for sfx "${cue.name}" at ${at.toFixed(2)}s, skipped`); continue; }
      inputs.push([clip, at, cue.gain || 0.8]);
    }
  }
}

// Music (optional): MUSIC=<file> MUSIC_GAIN=<linear>. It is ducked under the spoken lines (DUCK: the sidechain
// compressor's settings, keyed on the voices). Cut 3: audio/mix-cut3.sh prepares the music bed (start point, fades)
// and passes it here. STEMS=<dir> also writes the ducked music and the voices alone, to measure the gap between them.
const MUSIC = process.env.MUSIC, MUSIC_GAIN = process.env.MUSIC_GAIN || '1.6';
const DUCK = process.env.DUCK || 'threshold=0.02:ratio=6:attack=40:release=600';
const STEMS = process.env.STEMS;
const args = ['-y', '-loglevel', 'error', '-f', 'lavfi', '-t', total, '-i', 'anoisesrc=c=brown:a=0.012,lowpass=f=400'];
const chains = ['[0]aformat=sample_rates=48000:channel_layouts=stereo[bed]'];
inputs.forEach(([file, at, gain], i) => {
  args.push('-i', file);
  const ms = Math.max(0, Math.round(at * 1000));
  chains.push(`[${i + 1}]aformat=sample_rates=48000:channel_layouts=stereo,volume=${gain},adelay=${ms}|${ms}[a${i}]`);
});
const vox = inputs.map((x, i) => x[3] ? `[a${i}]` : null).filter(Boolean);
const fx = ['[bed]', ...inputs.map((x, i) => x[3] ? null : `[a${i}]`).filter(Boolean)];
chains.push(`${fx.join('')}amix=inputs=${fx.length}:normalize=0:duration=first[fx]`);
const finals = ['[fx]'];
if (vox.length) {
  chains.push(`${vox.join('')}amix=inputs=${vox.length}:normalize=0,apad[voxall]`);
  chains.push(MUSIC ? '[voxall]asplit=2[vox][vkey]' : '[voxall]anull[vox]');
  finals.push('[vox]');
}
if (MUSIC) {
  args.push('-i', MUSIC);
  const m = inputs.length + 1;
  chains.push(`[${m}]aformat=sample_rates=48000:channel_layouts=stereo,volume=${MUSIC_GAIN}[mus0]`);
  if (vox.length) chains.push(`[mus0][vkey]sidechaincompress=${DUCK}[mus]`);
  else chains.push('[mus0]anull[mus]');
  finals.push('[mus]');
}
// the final mix (built below, after any stem taps): peaks at most -1.9 dBFS (level=false: the limiter does not turn it back up)
const outs = ['-map', '[mix]', '-t', total, '-ar', '48000', out];
if (STEMS && MUSIC && vox.length) {   // tap the voices and the ducked music just before the final mix
  fs.mkdirSync(STEMS, { recursive: true });
  for (const k of ['vox', 'mus']) {
    const at = finals.indexOf(`[${k}]`);
    chains.push(`[${k}]asplit=2[${k}M][${k}S]`); finals[at] = `[${k}M]`;
    outs.push('-map', `[${k}S]`, '-t', total, '-ar', '48000', path.join(STEMS, `${k}.wav`));
  }
}
const last = `${finals.join('')}amix=inputs=${finals.length}:normalize=0:duration=first,alimiter=limit=0.8:level=false[mix]`;
args.push('-filter_complex', [...chains, last].join(';'), ...outs);
execFileSync('ffmpeg', args, { stdio: 'inherit' });
console.log(`${out}: ${inputs.length} cues mixed over ${total}s${MUSIC ? ', with music' : ''}`);
