// Builds the film's soundtrack from the cue files.
//   node audio/mix.js <total seconds> <out.wav> cues-O.json@0 cues-K.json@14
// Each cue file is placed at its offset. Voice cues are spoken with macOS `say` (voices below),
// sfx cues use audio/sfx/<name>.wav (synthesised) or the app's own sounds.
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
      const own = ['wav', 'm4a', 'aiff', 'mp3'].map(e => path.join(RECORDED, `${who}-${counts[who]}.${e}`)).find(fs.existsSync);
      let clip = own;
      if (!clip) {
        clip = path.join(work, `${who}-${counts[who]}.aiff`);
        const v = VOICES[who];
        execFileSync('say', ['-v', v.voice, '-r', String(v.rate), '-o', clip, cue.text.replace(/…/g, '...')]);
      }
      inputs.push([clip, at, VOICES[who].gain]);
    } else if (cue.kind === 'sfx') {
      const own = path.join(__dirname, 'sfx', `${cue.name}.wav`);
      const app = path.join(APP_SOUNDS, `${cue.name}.wav`);
      const clip = fs.existsSync(own) ? own : fs.existsSync(app) ? app : null;
      if (!clip) { console.warn(`no sound for sfx "${cue.name}" at ${at.toFixed(2)}s, skipped`); continue; }
      inputs.push([clip, at, cue.gain || 0.8]);
    }
  }
}

const args = ['-y', '-loglevel', 'error', '-f', 'lavfi', '-t', total, '-i', 'anoisesrc=c=brown:a=0.012,lowpass=f=400'];
const chains = ['[0]aformat=sample_rates=48000:channel_layouts=stereo[bed]'];
inputs.forEach(([file, at, gain], i) => {
  args.push('-i', file);
  const ms = Math.max(0, Math.round(at * 1000));
  chains.push(`[${i + 1}]aformat=sample_rates=48000:channel_layouts=stereo,volume=${gain},adelay=${ms}|${ms}[a${i}]`);
});
const labels = ['[bed]', ...inputs.map((_, i) => `[a${i}]`)].join('');
chains.push(`${labels}amix=inputs=${inputs.length + 1}:normalize=0:duration=first,alimiter=limit=0.9[mix]`);
args.push('-filter_complex', chains.join(';'), '-map', '[mix]', '-t', total, '-ar', '48000', out);
execFileSync('ffmpeg', args, { stdio: 'inherit' });
console.log(`${out}: ${inputs.length} cues mixed over ${total}s`);
