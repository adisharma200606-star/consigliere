'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const core = require('./core.js');
const scripts = require('./scripts.js');

// A small catalog: one searchable site, one tool, and three of his own commands.
const CATALOG = [
  { name: 'youtube', aliases: ['yt'], kind: 'site', target: 'https://www.youtube.com', profile: 'personal', searchTemplate: 'https://www.youtube.com/results?search_query={q}' },
  { name: 'timer', aliases: [], kind: 'tool', target: 'timer', takesWords: true },
  { name: 'weather', display: 'Weather', aliases: ['w'], kind: 'script', target: 'weather.sh', takesWords: true },
  { name: 'uptime', aliases: [], kind: 'script', target: 'uptime' },
  scripts.manifestEntry(scripts.parseManifest(JSON.stringify({ name: 'Todo', run: 'run.sh', takesWords: true, mode: 'list' }), 'todo').command)
];

// ------------------------------------------------------------------ plans

// [typed, expected plan]
const PLAN_CASES = [
  ['weather', { type: 'runScript', script: 'weather.sh', args: [], entry: 'weather' }],
  ['weather berlin', { type: 'runScript', script: 'weather.sh', args: ['berlin'], entry: 'weather' }],
  ['weather  new   york', { type: 'runScript', script: 'weather.sh', args: ['new', 'york'], entry: 'weather' }],
  ['w paris', { type: 'runScript', script: 'weather.sh', args: ['paris'], entry: 'weather' }],
  ['uptime', { type: 'runScript', script: 'uptime', args: [], entry: 'uptime' }],
  // uptime takes no words: the extra word does not become an argument.
  ['uptime now', { type: 'runScript', script: 'uptime', args: [], entry: 'uptime' }],
  ['todo buy milk', { type: 'runScript', script: 'todo/run.sh', args: ['buy', 'milk'], entry: 'todo' }],
  // His commands only take words after their name, never before it ("10 min timer" is for tools).
  ['berlin weather', null],
  ['timer 10', { type: 'openTool', tool: 'timer', argument: '10', entry: 'timer' }],
  ['yt lofi', { type: 'openURL', url: 'https://www.youtube.com/results?search_query=lofi', profile: 'personal', entry: 'youtube' }]
];

function planFor(typed) {
  return core.plan(core.match(typed, CATALOG, {}));
}

test('a command name runs its program, with the words after it as arguments', () => {
  for (const [typed, expected] of PLAN_CASES) {
    if (expected === null) continue;
    assert.deepStrictEqual(planFor(typed), expected, typed);
  }
});

test('words before a command name do not run it', () => {
  const plan = planFor('berlin weather');
  assert.ok(!plan || plan.type !== 'runScript' || plan.args.length === 0, JSON.stringify(plan));
});

test('words are split only at spaces, tabs and line breaks', () => {
  assert.deepStrictEqual(core.splitWords('  a\tb\r\nc  '), ['a', 'b', 'c']);
  assert.deepStrictEqual(core.splitWords(''), []);
  assert.deepStrictEqual(core.splitWords(null), []);
});

// ------------------------------------------------------------------ output

const LONG_LINE = 'x'.repeat(300);
const MANY = JSON.stringify({ items: Array.from({ length: 25 }, (_, i) => ({ title: 'row ' + (i + 1) })) });
const EMOJI_TITLE = 'a'.repeat(119) + '😀😀';
const HUGE_JSON = JSON.stringify({ items: [{ title: 'y'.repeat(30000) }] });

// [what it printed, mode, expected]
const OUTPUT_CASES = [
  ['{"items":[{"title":"Sunny","subtitle":"22°C","arg":"https://wttr.in/berlin"},{"title":"Rain later"}]}', undefined,
    { type: 'items', items: [{ title: 'Sunny', subtitle: '22°C', arg: 'https://wttr.in/berlin' }, { title: 'Rain later', subtitle: '', arg: 'Rain later' }] }],
  ['  \n{"items":[{"title":"  padded  ","subtitle":5,"arg":"   "}]}\n', 'list',
    { type: 'items', items: [{ title: 'padded', subtitle: '', arg: 'padded' }] }],
  ['Sunny, 22°C\nmore detail\n', undefined, { type: 'line', text: 'Sunny, 22°C' }],
  ['\n\n  hello  \r\nworld', 'list', { type: 'line', text: 'hello' }],
  ['', undefined, { type: 'empty' }],
  ['   \n\t ', 'no-view', { type: 'empty' }],
  [null, undefined, { type: 'empty' }],
  ['{"items": [', undefined, { type: 'error', text: 'it printed broken JSON' }],
  ['{"title":"x"}', undefined, { type: 'error', text: 'its JSON has no "items" list' }],
  ['{"items": 3}', 'list', { type: 'error', text: 'its JSON has no "items" list' }],
  ['{"items": []}', undefined, { type: 'empty' }],
  ['{"items": [{"subtitle":"no title"}, {"title": 7}, {"title": "   "}, "text", null, ["a"]]}', undefined, { type: 'empty' }],
  [MANY, undefined, { type: 'items', items: Array.from({ length: 20 }, (_, i) => ({ title: 'row ' + (i + 1), subtitle: '', arg: 'row ' + (i + 1) })) }],
  [JSON.stringify({ items: [{ title: EMOJI_TITLE }] }), undefined,
    { type: 'items', items: [{ title: 'a'.repeat(119) + '…', subtitle: '', arg: EMOJI_TITLE }] }],
  [LONG_LINE + '\nsecond', undefined, { type: 'line', text: 'x'.repeat(199) + '…' }],
  [HUGE_JSON, undefined, { type: 'error', text: 'it printed too much' }],
  ['{"items":[{"title":"shown as text"}]}', 'no-view', { type: 'line', text: '{"items":[{"title":"shown as text"}]}' }],
  ['[1, 2, 3]', undefined, { type: 'line', text: '[1, 2, 3]' }]
];

test('what a program prints is read as a list, a line, nothing, or an error', () => {
  for (const [stdout, mode, expected] of OUTPUT_CASES) {
    assert.deepStrictEqual(scripts.parseOutput(stdout, mode), expected, String(stdout).slice(0, 60));
  }
});

// [run, mode, expected]
const OUTCOME_CASES = [
  [{ exitCode: 0, stdout: 'done', stderr: '', timedOut: false }, undefined, { type: 'line', text: 'done' }],
  [{ exitCode: 0, stdout: '', stderr: 'a warning', timedOut: false }, 'no-view', { type: 'empty' }],
  [{ exitCode: 15, stdout: 'half', stderr: '', timedOut: true }, undefined, { type: 'error', text: 'it took longer than 5 seconds' }],
  [{ exitCode: 1, stdout: 'ignored', stderr: '\ncurl: could not resolve host\nmore', timedOut: false }, undefined,
    { type: 'error', text: 'curl: could not resolve host' }],
  [{ exitCode: 1, stdout: 'oops', stderr: '', timedOut: false }, undefined, { type: 'error', text: 'oops' }],
  [{ exitCode: 2, stdout: '', stderr: '  ', timedOut: false }, 'list', { type: 'error', text: 'it stopped with code 2' }]
];

test('a program that hangs or fails gives a short reason', () => {
  for (const [run, mode, expected] of OUTCOME_CASES) {
    assert.deepStrictEqual(scripts.outcome(run, mode), expected, JSON.stringify(run));
  }
  assert.strictEqual(scripts.failureLine('Weather', 'it took longer than 5 seconds'), 'Weather: it took longer than 5 seconds');
});

// [arg, expected]
const CHOICE_CASES = [
  ['https://wttr.in/berlin', { type: 'openURL', url: 'https://wttr.in/berlin' }],
  ['HTTP://example.com', { type: 'openURL', url: 'HTTP://example.com' }],
  ['ftp://example.com', { type: 'copy', text: 'ftp://example.com' }],
  ['22°C and sunny', { type: 'copy', text: '22°C and sunny' }]
];

test('a picked row opens a web address, or else is copied', () => {
  for (const [arg, expected] of CHOICE_CASES) {
    assert.deepStrictEqual(scripts.choose({ title: 't', subtitle: '', arg }), expected, arg);
  }
});

// ------------------------------------------------------------------ paths

const FOLDER = '/Users/a/.consigliere/commands';
// What the system's realpath would say. The commands folder itself is behind a symbolic link.
const REAL = {
  '/Users/a/.consigliere/commands': '/private/u/commands',
  '/Users/a/.consigliere/commands/weather.sh': '/private/u/commands/weather.sh',
  '/Users/a/.consigliere/commands/todo/run.sh': '/private/u/commands/todo/run.sh',
  '/Users/a/.consigliere/commands/link-out': '/usr/bin/say',
  '/Users/a/.consigliere/commands/../secret.sh': '/Users/a/.consigliere/secret.sh',
  '/Users/a/.consigliere/commands/sneaky': '/private/u/commands-evil/x',
  '/Users/a/.consigliere/commands/inner-link': '/private/u/commands/weather.sh'
};

// [folder, target, expected]
const PATH_CASES = [
  [FOLDER, 'weather.sh', { ok: true, path: '/private/u/commands/weather.sh' }],
  [FOLDER + '/', ' todo/run.sh ', { ok: true, path: '/private/u/commands/todo/run.sh' }],
  [FOLDER, 'inner-link', { ok: true, path: '/private/u/commands/weather.sh' }],
  [FOLDER, 'link-out', { ok: false, problem: 'only files inside the commands folder may run' }],
  [FOLDER, '../secret.sh', { ok: false, problem: 'only files inside the commands folder may run' }],
  [FOLDER, 'sneaky', { ok: false, problem: 'only files inside the commands folder may run' }],
  [FOLDER, '/bin/rm', { ok: false, problem: 'only files inside the commands folder may run' }],
  [FOLDER, '~/x.sh', { ok: false, problem: 'only files inside the commands folder may run' }],
  [FOLDER, 'missing.sh', { ok: false, problem: 'no file called missing.sh in the commands folder' }],
  [FOLDER, '   ', { ok: false, problem: 'no file named' }],
  ['/nowhere', 'weather.sh', { ok: false, problem: 'there is no commands folder' }]
];

test('only files inside the commands folder may run, symbolic links resolved', () => {
  const realpath = p => REAL[p] || null;
  for (const [folder, target, expected] of PATH_CASES) {
    assert.deepStrictEqual(scripts.checkPath(folder, target, realpath), expected, target);
  }
});

// ------------------------------------------------------------------ manifests

const FULL = JSON.stringify({
  name: 'Weather Now', aliases: ['W', ' forecast ', ''], takesWords: true, mode: 'list', run: 'weather.sh',
  preferences: [
    { key: 'city', title: 'City', type: 'text', default: 'Berlin' },
    { key: 'apiToken', title: 'API token', type: 'password' },
    { key: 'metric', type: 'checkbox', default: true }
  ]
});

// [text, folder, expected]
const MANIFEST_CASES = [
  [FULL, 'weather', { ok: true, command: {
    folder: 'weather', name: 'weather now', display: 'Weather Now', aliases: ['w', 'forecast'], takesWords: true, mode: 'list', run: 'weather.sh',
    preferences: [
      { key: 'city', title: 'City', type: 'text', default: 'Berlin' },
      { key: 'apiToken', title: 'API token', type: 'password', default: '' },
      { key: 'metric', title: 'metric', type: 'checkbox', default: 'true' }
    ] } }],
  ['{"name":" Uptime ","run":"up"}', 'up', { ok: true, command: {
    folder: 'up', name: 'uptime', display: 'Uptime', aliases: [], takesWords: false, mode: 'no-view', run: 'up', preferences: [] } }],
  ['{"name":"x",', 'f', { ok: false, problem: 'manifest.json is not valid JSON' }],
  ['[]', 'f', { ok: false, problem: 'manifest.json must be one object' }],
  ['{"run":"a"}', 'f', { ok: false, problem: '"name" is missing' }],
  ['{"name":"  ","run":"a"}', 'f', { ok: false, problem: '"name" is missing' }],
  ['{"name":"x","run":"a","aliases":"w"}', 'f', { ok: false, problem: '"aliases" must be a list of words' }],
  ['{"name":"x","run":"a","aliases":["w",1]}', 'f', { ok: false, problem: '"aliases" must be a list of words' }],
  ['{"name":"x","run":"a","takesWords":"yes"}', 'f', { ok: false, problem: '"takesWords" must be true or false' }],
  ['{"name":"x","run":"a","mode":"view"}', 'f', { ok: false, problem: '"mode" must be "no-view" or "list"' }],
  ['{"name":"x"}', 'f', { ok: false, problem: '"run" is missing' }],
  ['{"name":"x","run":"/bin/sh"}', 'f', { ok: false, problem: '"run" must name a file in the command\'s own folder' }],
  ['{"name":"x","run":"~/a.sh"}', 'f', { ok: false, problem: '"run" must name a file in the command\'s own folder' }],
  ['{"name":"x","run":"../other/a.sh"}', 'f', { ok: false, problem: '"run" must name a file in the command\'s own folder' }],
  ['{"name":"x","run":"a","preferences":{}}', 'f', { ok: false, problem: '"preferences" must be a list' }],
  ['{"name":"x","run":"a","preferences":["city"]}', 'f', { ok: false, problem: 'preference 1 must be an object' }],
  ['{"name":"x","run":"a","preferences":[{"key":"my-city"}]}', 'f', { ok: false, problem: 'preference 1 needs a "key" made of letters, digits and _' }],
  ['{"name":"x","run":"a","preferences":[{"key":"city"},{"key":"CITY"}]}', 'f', { ok: false, problem: 'two preferences are called CITY' }],
  ['{"name":"x","run":"a","preferences":[{"key":"city","type":"number"}]}', 'f', { ok: false, problem: 'city: "type" must be text, password or checkbox' }],
  ['{"name":"x","run":"a","preferences":[{"key":"on","type":"checkbox","default":"yes"}]}', 'f', { ok: false, problem: 'on: "default" must be true or false' }],
  ['{"name":"x","run":"a","preferences":[{"key":"n","default":3}]}', 'f', { ok: false, problem: 'n: "default" must be text' }]
];

test('a manifest is read, or refused with a reason he can act on', () => {
  for (const [text, folder, expected] of MANIFEST_CASES) {
    assert.deepStrictEqual(scripts.parseManifest(text, folder), expected, text);
  }
});

test('a manifest command becomes a catalog entry', () => {
  const command = scripts.parseManifest(FULL, 'weather').command;
  assert.deepStrictEqual(scripts.manifestEntry(command), {
    name: 'weather now', display: 'Weather Now', aliases: ['w', 'forecast'], kind: 'script', target: 'weather/weather.sh', takesWords: true
  });
});

// [values, expected environment]
const ENV_CASES = [
  [{}, { CONSIGLIERE_PREF_CITY: 'Berlin', CONSIGLIERE_PREF_APITOKEN: '', CONSIGLIERE_PREF_METRIC: 'true' }],
  [{ city: 'Paris', apiToken: 'abc', metric: 'false' }, { CONSIGLIERE_PREF_CITY: 'Paris', CONSIGLIERE_PREF_APITOKEN: 'abc', CONSIGLIERE_PREF_METRIC: 'false' }],
  [{ metric: 'yes', other: 'ignored' }, { CONSIGLIERE_PREF_CITY: 'Berlin', CONSIGLIERE_PREF_APITOKEN: '', CONSIGLIERE_PREF_METRIC: 'false' }]
];

test('preferences reach the program as CONSIGLIERE_PREF_ variables', () => {
  const command = scripts.parseManifest(FULL, 'weather').command;
  for (const [values, expected] of ENV_CASES) {
    assert.deepStrictEqual(scripts.prefEnv(command, values), expected, JSON.stringify(values));
  }
});

// ------------------------------------------------------------------ fixture

test('write scripts fixtures', () => {
  const realpath = p => REAL[p] || null;
  const full = scripts.parseManifest(FULL, 'weather').command;
  fs.writeFileSync(path.join(__dirname, '..', 'fixtures', 'scripts.json'), JSON.stringify({
    limits: scripts.LIMITS,
    envPrefix: scripts.ENV_PREFIX,
    catalog: CATALOG,
    plans: PLAN_CASES.map(([typed]) => ({ typed, plan: planFor(typed) })),
    outputs: OUTPUT_CASES.map(([stdout, mode]) => ({ stdout, mode: mode === undefined ? null : mode, result: scripts.parseOutput(stdout, mode) })),
    outcomes: OUTCOME_CASES.map(([run, mode]) => ({ run, mode: mode === undefined ? null : mode, result: scripts.outcome(run, mode) })),
    failure: { name: 'Weather', text: 'it took longer than 5 seconds', line: scripts.failureLine('Weather', 'it took longer than 5 seconds') },
    choices: CHOICE_CASES.map(([arg]) => ({ arg, action: scripts.choose({ title: 't', subtitle: '', arg }) })),
    realpaths: REAL,
    paths: PATH_CASES.map(([folder, target]) => ({ folder, target, result: scripts.checkPath(folder, target, realpath) })),
    manifests: MANIFEST_CASES.map(([text, folder]) => ({ text, folder, result: scripts.parseManifest(text, folder) })),
    entry: scripts.manifestEntry(full),
    env: ENV_CASES.map(([values]) => ({ manifest: FULL, folder: 'weather', values, env: scripts.prefEnv(full, values) }))
  }, null, 2));
});
