'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const lyrics = require('./lyrics.js');

const PARSE = {
  simple: '[00:12.34] First line\n[00:15.00]Second line\n',
  shortFractions: '[00:01.5]half\n[00:02.05]twentieth\n[00:03.005]five ms\n[01:00]no fraction',
  colonFraction: '[00:04:50]colon style',
  chorusTwice: '[00:30.00][01:10.00] Chorus\n[00:40.00] Verse',
  chorusWithSpace: '[00:30.00] [01:10.00]Chorus',
  tagsSkipped: '[ar:Someone]\n[ti:A Song]\n[length: 03:20]\n[00:01.00]Words',
  offsetEarlier: '[offset:+500]\n[00:01.00]one\n[00:02.00]two',
  offsetLater: '[offset: -250]\n[00:01.00]one',
  offsetNeverBelowZero: '[offset:+3000]\n[00:01.00]one',
  pausesKept: '[00:00.00]\n[00:01.00]one\n[00:05.00]\n[00:09.00]two',
  outOfOrder: '[00:09.00]late\n[00:01.00]early',
  sameTimeKeepsOrder: '[00:01.00]a\n[00:01.00]b',
  windowsEndings: '[00:01.00]one\r\n[00:02.00]two\r\n',
  leadingSpaces: '   [00:01.00]indented',
  stampInMiddleIsWords: '[00:01.00]see [00:02.00] here',
  plainTextOnly: 'no stamps at all\njust words',
  fourDigitMinutesRejected: '[1234:00.00]nope\n[00:01.00]yes',
  empty: ''
};

const LINE_AT = {
  lines: lyrics.parse('[00:01.00]a\n[00:05.00]b\n[00:09.00]c'),
  at: [0, 999, 1000, 4999, 5000, 8000, 9000, 600000]
};

const TITLES = [
  'Bohemian Rhapsody - Remastered 2011',
  'Song (feat. Someone Else)',
  'Song [feat. Someone]',
  'Song (with Friend)',
  'Track - Live at Wembley',
  'Track - Radio Edit',
  'Track - 2015 Remaster',
  'Mono - Single Version',
  'Love Me Do - Mono / Remastered',
  'Song (Remastered 2009) - Deluxe Edition',
  'Just A Title',
  'Title - With A Dash',
  '(feat. Only)',
  '  Spaces   Around  '
];

const PICK = {
  exactSynced: { duration: 200000, records: [{ duration: 200.4, syncedLyrics: '[00:01.00]hi', plainLyrics: 'hi' }] },
  plainWhenNoTimes: { duration: 200000, records: [{ duration: 200, syncedLyrics: null, plainLyrics: '\nline one\n\nline two\n\n' }] },
  syncedBeatsPlain: {
    duration: 180000,
    records: [{ duration: 180, plainLyrics: 'plain' }, { duration: 181, syncedLyrics: '[00:02.00]timed', plainLyrics: 'timed' }]
  },
  closestLength: {
    duration: 180000,
    records: [{ duration: 182.5, syncedLyrics: '[00:01.00]far' }, { duration: 180.2, syncedLyrics: '[00:01.00]near' }]
  },
  tooDifferentIgnored: { duration: 180000, records: [{ duration: 240, syncedLyrics: '[00:01.00]live version' }] },
  unknownLengthTakesAny: { duration: 0, records: [{ duration: 240, syncedLyrics: '[00:01.00]any' }] },
  instrumental: { duration: 100000, records: [{ duration: 100, instrumental: true, syncedLyrics: null, plainLyrics: null }] },
  emptySyncedFallsToPlain: { duration: 100000, records: [{ duration: 100, syncedLyrics: 'no stamps here', plainLyrics: 'words' }] },
  nothing: { duration: 100000, records: [] },
  nullRecord: { duration: 100000, records: [null] },
  tieTakesFirst: {
    duration: 100000,
    records: [{ duration: 100, syncedLyrics: '[00:01.00]first' }, { duration: 100, syncedLyrics: '[00:01.00]second' }]
  }
};

test('lyrics: a timed line becomes its time in milliseconds and its words', () => {
  assert.deepStrictEqual(lyrics.parse(PARSE.simple), [{ t: 12340, text: 'First line' }, { t: 15000, text: 'Second line' }]);
  assert.deepStrictEqual(lyrics.parse(PARSE.shortFractions).map((l) => l.t), [1500, 2050, 3005, 60000]);
  assert.deepStrictEqual(lyrics.parse(PARSE.colonFraction), [{ t: 4500, text: 'colon style' }]);
});

test('lyrics: a chorus written once with two times appears twice, in time order', () => {
  assert.deepStrictEqual(lyrics.parse(PARSE.chorusTwice), [
    { t: 30000, text: 'Chorus' }, { t: 40000, text: 'Verse' }, { t: 70000, text: 'Chorus' }
  ]);
  assert.deepStrictEqual(lyrics.parse(PARSE.chorusWithSpace).map((l) => l.t), [30000, 70000]);
});

test('lyrics: tags are skipped and the offset moves every line', () => {
  assert.deepStrictEqual(lyrics.parse(PARSE.tagsSkipped), [{ t: 1000, text: 'Words' }]);
  assert.deepStrictEqual(lyrics.parse(PARSE.offsetEarlier).map((l) => l.t), [500, 1500]);
  assert.deepStrictEqual(lyrics.parse(PARSE.offsetLater).map((l) => l.t), [1250]);
  assert.deepStrictEqual(lyrics.parse(PARSE.offsetNeverBelowZero).map((l) => l.t), [0]);
});

test('lyrics: pauses in the middle are kept, a pause at the start is dropped', () => {
  assert.deepStrictEqual(lyrics.parse(PARSE.pausesKept), [
    { t: 1000, text: 'one' }, { t: 5000, text: '' }, { t: 9000, text: 'two' }
  ]);
});

test('lyrics: odd files still read sensibly', () => {
  assert.deepStrictEqual(lyrics.parse(PARSE.outOfOrder).map((l) => l.text), ['early', 'late']);
  assert.deepStrictEqual(lyrics.parse(PARSE.sameTimeKeepsOrder).map((l) => l.text), ['a', 'b']);
  assert.deepStrictEqual(lyrics.parse(PARSE.windowsEndings).map((l) => l.text), ['one', 'two']);
  assert.deepStrictEqual(lyrics.parse(PARSE.leadingSpaces), [{ t: 1000, text: 'indented' }]);
  assert.deepStrictEqual(lyrics.parse(PARSE.stampInMiddleIsWords), [{ t: 1000, text: 'see [00:02.00] here' }]);
  assert.deepStrictEqual(lyrics.parse(PARSE.plainTextOnly), []);
  assert.deepStrictEqual(lyrics.parse(PARSE.fourDigitMinutesRejected), [{ t: 1000, text: 'yes' }]);
  assert.deepStrictEqual(lyrics.parse(PARSE.empty), []);
});

test('lyrics: the line being sung is the last one that has started', () => {
  assert.deepStrictEqual(LINE_AT.at.map((ms) => lyrics.lineAt(LINE_AT.lines, ms)), [-1, -1, 0, 0, 1, 1, 2, 2]);
  assert.strictEqual(lyrics.lineAt([], 5000), -1);
});

test('lyrics: the extras Spotify adds to titles come off for the looser search', () => {
  assert.deepStrictEqual(TITLES.map(lyrics.cleanTitle), [
    'Bohemian Rhapsody', 'Song', 'Song', 'Song', 'Track', 'Track', 'Track', 'Mono', 'Love Me Do', 'Song',
    'Just A Title', 'Title - With A Dash', '(feat. Only)', 'Spaces Around'
  ]);
});

test('lyrics: the answer picked is timed if possible, the right length, and the closest', () => {
  const kinds = {};
  for (const [name, c] of Object.entries(PICK)) kinds[name] = lyrics.pick(c.records, c.duration);
  assert.deepStrictEqual(kinds.exactSynced, { kind: 'synced', lines: [{ t: 1000, text: 'hi' }] });
  assert.deepStrictEqual(kinds.plainWhenNoTimes, { kind: 'plain', text: ['line one', '', 'line two'] });
  assert.deepStrictEqual(kinds.syncedBeatsPlain.lines[0].text, 'timed');
  assert.deepStrictEqual(kinds.closestLength.lines[0].text, 'near');
  assert.deepStrictEqual(kinds.tooDifferentIgnored, { kind: 'none' });
  assert.deepStrictEqual(kinds.unknownLengthTakesAny.lines[0].text, 'any');
  assert.deepStrictEqual(kinds.instrumental, { kind: 'instrumental' });
  assert.deepStrictEqual(kinds.emptySyncedFallsToPlain, { kind: 'plain', text: ['words'] });
  assert.deepStrictEqual(kinds.nothing, { kind: 'none' });
  assert.deepStrictEqual(kinds.nullRecord, { kind: 'none' });
  assert.deepStrictEqual(kinds.tieTakesFirst.lines[0].text, 'first');
});

test('write lyrics fixtures', () => {
  fs.writeFileSync(path.join(__dirname, '..', 'fixtures', 'lyrics.json'), JSON.stringify({
    lengthSlackMs: lyrics.LENGTH_SLACK_MS,
    parse: Object.entries(PARSE).map(([name, lrc]) => ({ name, lrc, lines: lyrics.parse(lrc) })),
    lineAt: { lines: LINE_AT.lines, cases: LINE_AT.at.map((ms) => ({ ms, index: lyrics.lineAt(LINE_AT.lines, ms) })) },
    titles: TITLES.map((title) => ({ title, cleaned: lyrics.cleanTitle(title) })),
    pick: Object.entries(PICK).map(([name, c]) => ({ name, duration: c.duration, records: c.records, lyrics: lyrics.pick(c.records, c.duration) }))
  }, null, 2));
});
