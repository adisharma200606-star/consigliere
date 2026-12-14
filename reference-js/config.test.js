'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const c = require('./config.js');
const CATALOG = require('../defaults/catalog.json');        // what a new install gets
const CATALOG_V0 = require('../defaults/catalog-v0.json');  // the built-ins before configVersion

const migrate = (raw) => c.migrateConfig(raw, CATALOG_V0);
const oldBuild = (raw) => c.effective(raw, c.VERSION_0_DEFAULTS, CATALOG_V0);   // how a build before this read it
const newBuild = (raw) => c.effective(migrate(raw), c.NEUTRAL_DEFAULTS, CATALOG); // how this build reads it

const mine = { name: 'reddit', aliases: [], kind: 'site', target: 'https://www.reddit.com' };

// An old config that never wrote any of the changed keys down.
const BARE_OLD = { speak: true, hotkeys: { open: 'opt+space' } };
// An old config that set every changed key itself, to values other than the old defaults.
const CHOSEN_OLD = {
  browser: 'com.brave.Browser', speechLocale: 'en-GB', gnani: { on: true, language: 'hi-IN,en-IN' },
  jobs: { openListAt: '', groups: [], smart: false, bedtime: '23:00' }, catalog: [mine]
};
// Half and half: the blocks exist but some keys inside them do not; one key is null.
const PARTIAL_OLD = {
  browser: null, gnani: { on: true }, jobs: { bedtime: '23:45', groups: ['gym'] }, catalog: [mine]
};
// Like Adi's: everything written down except the gnani block, which arrived after his file was last saved.
const LIKE_ADIS = {
  browser: 'com.officecommun.search', speechLocale: 'en-IN',
  jobs: { dayStart: '09:00', bedtime: '00:30', openListAt: '10:00', groups: ['work', 'general'], smart: true },
  catalog: CATALOG_V0.concat([mine]), tuner: { a4: 440 }
};

test('config: an old config gets every changed default pinned, then the current version', () => {
  assert.deepStrictEqual(migrate(BARE_OLD), {
    speak: true, hotkeys: { open: 'opt+space' },
    browser: 'com.officecommun.search', speechLocale: 'en-IN', gnani: { language: 'en-IN' },
    jobs: { openListAt: '10:00', groups: ['work', 'general'], smart: true },
    catalog: CATALOG_V0, configVersion: 1
  });
});

test('config: values he chose are never touched, only the version is added', () => {
  assert.deepStrictEqual(migrate(CHOSEN_OLD), Object.assign({}, CHOSEN_OLD, { configVersion: 1 }));
});

test('config: inside a block, only the missing keys are pinned; null counts as missing', () => {
  assert.deepStrictEqual(migrate(PARTIAL_OLD), {
    browser: 'com.officecommun.search', speechLocale: 'en-IN',
    gnani: { on: true, language: 'en-IN' },
    jobs: { bedtime: '23:45', groups: ['gym'], openListAt: '10:00', smart: true },
    catalog: [mine], configVersion: 1
  });
});

test('config: a brand-new install gets the neutral defaults', () => {
  assert.deepStrictEqual(migrate(null), { configVersion: 1 });
  assert.deepStrictEqual(newBuild(null), {
    browser: '', speechLocale: '', gnaniLanguage: '',
    jobs: { openListAt: '', groups: [], smart: false }, catalog: CATALOG
  });
});

test('config: a config already at the current version (or newer) is left exactly as it is', () => {
  const current = { configVersion: 1, speak: false };
  assert.deepStrictEqual(migrate(current), current, 'nothing pinned: its missing keys mean the new defaults');
  assert.deepStrictEqual(migrate({ configVersion: 7, browser: 'x' }), { configVersion: 7, browser: 'x' });
});

test('config: a version that is not a whole number counts as 0', () => {
  assert.strictEqual(c.versionOf({ configVersion: '1' }), 0);
  assert.strictEqual(c.versionOf({ configVersion: true }), 0);
  assert.strictEqual(c.versionOf({ configVersion: 1.5 }), 0);
  assert.strictEqual(c.versionOf({ configVersion: -1 }), 0);
  assert.strictEqual(c.versionOf({}), 0);
  assert.strictEqual(migrate({ configVersion: '1' }).browser, 'com.officecommun.search');
});

test('config: a block that is not an object is left alone', () => {
  assert.deepStrictEqual(migrate({ jobs: 'oops', gnani: [1] }).jobs, 'oops');
  assert.deepStrictEqual(migrate({ jobs: 'oops', gnani: [1] }).gnani, [1]);
});

test('config: migrating twice is the same as migrating once', () => {
  [BARE_OLD, CHOSEN_OLD, PARTIAL_OLD, LIKE_ADIS, {}, null, { configVersion: 1 }].forEach((raw) => {
    const once = migrate(raw);
    assert.deepStrictEqual(migrate(once), once);
  });
});

test('config: the input is never changed', () => {
  const raw = JSON.parse(JSON.stringify(PARTIAL_OLD));
  migrate(raw);
  assert.deepStrictEqual(raw, PARTIAL_OLD);
});

test('config: for every old config, the new build behaves exactly like the old one', () => {
  [BARE_OLD, CHOSEN_OLD, PARTIAL_OLD, LIKE_ADIS, {}].forEach((raw) => {
    assert.deepStrictEqual(newBuild(raw), oldBuild(raw), JSON.stringify(raw).slice(0, 80));
  });
});

// Added to the defaults after version 0 was frozen. A config that predates them gets them through the
// catalog merge (migrate.js), like any new built-in, so nothing needs pinning for them.
// flip, flip 90, flip 270: Adi, 15 Dec 2026, "it'll be a fun thing, not just 180".
const ADDED_SINCE_V0 = ['flip', 'flip 90', 'flip 270'];

test('catalog: the new-install catalog only drops things; everything kept is unchanged or lost one alias', () => {
  const v0 = Object.fromEntries(CATALOG_V0.map(e => [e.name, e]));
  CATALOG.filter(e => !ADDED_SINCE_V0.includes(e.name)).forEach((e) => {
    assert.ok(v0[e.name], e.name + ' was in version 0');
    const { aliases, ...rest } = e;
    const { aliases: oldAliases, ...oldRest } = v0[e.name];
    assert.deepStrictEqual(rest, oldRest, e.name);
    assert.ok(aliases.every(a => oldAliases.includes(a)), e.name + ' only lost aliases');
  });
  const names = CATALOG.map(e => e.name);
  ['steam', 'duolingo', 'linkedin', 'claude', 'whatsapp', 'ipod', 'vs code'].forEach((n) => {
    assert.ok(!names.includes(n), n + ' is not a new-install default');
  });
  assert.ok(!CATALOG.find(e => e.name === 'pet').aliases.includes('dragonite'));
  CATALOG_V0.filter(e => e.kind === 'tool' && e.target !== 'ipod').forEach((t) => {
    assert.ok(names.includes(t.name), 'tool kept: ' + t.name);
  });
});

test('write config fixtures', () => {
  const inputs = [BARE_OLD, CHOSEN_OLD, PARTIAL_OLD, LIKE_ADIS, {}, null, { configVersion: 1, speak: false },
    { configVersion: 7, browser: 'x' }, { configVersion: '1' }, { configVersion: true }, { jobs: 'oops', gnani: [1] },
    { gnani: null, jobs: null, catalog: null }];
  const cases = inputs.map(input => ({ input, output: migrate(input) }));
  const fixture = {
    currentVersion: c.CONFIG_VERSION,
    version0Defaults: c.VERSION_0_DEFAULTS,
    neutralDefaults: c.NEUTRAL_DEFAULTS,
    catalog: CATALOG,
    version0Catalog: CATALOG_V0,
    cases
  };
  fs.writeFileSync(path.join(__dirname, '..', 'fixtures', 'config.json'), JSON.stringify(fixture, null, 2));
});
