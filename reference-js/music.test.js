'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const music = require('./music.js');

const CLEAN = [
  ['slipknot on spotify', 'slipknot'],
  ['slipknot spotify', 'slipknot'],
  ['Slipknot from Spotify please', 'Slipknot'],
  ['the song duality', 'duality'],
  ['songs by deftones', 'deftones'],
  ['something by beabadoobee on spotify', 'beabadoobee'],
  ['duality by slipknot', 'duality slipknot'],
  ['playlist gym heavy', 'gym heavy'],
  ['some radiohead', 'radiohead'],
  ['spotify', 'spotify'],
  ['in rainbows', 'in rainbows'],
  ['  weird fishes  ', 'weird fishes']
];

const LIBRARY = [
  { name: 'gym, heavy', kind: 'playlist', uri: 'spotify:playlist:gym' },
  { name: 'late night drive', kind: 'playlist', uri: 'spotify:playlist:night' },
  { name: 'Slipknot', kind: 'artist', uri: 'spotify:artist:slip' },
  { name: 'Slipknot', kind: 'album', uri: 'spotify:album:slip' },
  { name: 'In Rainbows', kind: 'album', uri: 'spotify:album:rainbows' },
  { name: 'Duality', kind: 'track', uri: 'spotify:track:duality', artist: 'Slipknot' },
  { name: 'Night', kind: 'track', uri: 'spotify:track:night', artist: 'Someone' },
  { name: 'Coffee', kind: 'track', uri: 'spotify:track:coffee', artist: 'beabadoobee' }
];

const LIBRARY_CASES = [
  ['gym heavy', 'spotify:playlist:gym'],
  ['Gym, Heavy', 'spotify:playlist:gym'],
  ['slipknot', 'spotify:artist:slip'],
  ['late night', 'spotify:playlist:night'],
  ['in rainbows', 'spotify:album:rainbows'],
  ['duality', 'spotify:track:duality'],
  ['night', 'spotify:track:night'],
  ['ab', null],
  ['metallica', null],
  ['', null]
];

const SEARCH = {
  artists: [{ name: 'Slipknot', kind: 'artist', uri: 'spotify:artist:slip' }, { name: 'Reble', kind: 'artist', uri: 'spotify:artist:reble' }],
  tracks: [
    { name: 'Psychosocial', kind: 'track', uri: 'spotify:track:psycho', artist: 'Slipknot' },
    { name: 'Duality', kind: 'track', uri: 'spotify:track:duality', artist: 'Slipknot' },
    { name: 'Coffee', kind: 'track', uri: 'spotify:track:coffee', artist: 'beabadoobee' }
  ],
  albums: [{ name: 'Iowa', kind: 'album', uri: 'spotify:album:iowa' }],
  playlists: [{ name: 'Nu Metal Gym', kind: 'playlist', uri: 'spotify:playlist:numetal' }]
};
const UNRELATED = { artists: [{ name: 'Reble', kind: 'artist', uri: 'spotify:artist:reble' }],
  tracks: [{ name: "B's On The Table", kind: 'track', uri: 'spotify:track:bs', artist: 'Reble' }] };

const SEARCH_CASES = [
  ['slipknot', SEARCH, 'spotify:artist:slip'],
  ['duality slipknot', SEARCH, 'spotify:track:duality'],
  ['coffee', SEARCH, 'spotify:track:coffee'],
  ['iowa', SEARCH, 'spotify:album:iowa'],
  ['nu metal gym', SEARCH, 'spotify:playlist:numetal'],
  ['psychosocial live', SEARCH, 'spotify:track:psycho'],
  ['slipknot', UNRELATED, null],
  ['', SEARCH, null]
];

test('music: the words around a name are taken off', () => {
  for (const [input, want] of CLEAN) assert.strictEqual(music.cleanQuery(input), want, input);
});

test('music: his own library is matched by name, playlists first when names tie', () => {
  for (const [q, want] of LIBRARY_CASES) {
    const got = music.pickFromLibrary(q, LIBRARY);
    assert.strictEqual(got ? got.uri : null, want, q);
  }
});

test('music: a search result is only played when its name matches', () => {
  for (const [q, results, want] of SEARCH_CASES) {
    const got = music.pickSearchResult(q, results);
    assert.strictEqual(got ? got.uri : null, want, q);
  }
});

test('write music fixtures', () => {
  const out = {
    clean: CLEAN.map(([input]) => ({ input, output: music.cleanQuery(input) })),
    library: LIBRARY,
    libraryCases: LIBRARY_CASES.map(([q]) => { const g = music.pickFromLibrary(q, LIBRARY); return { query: q, uri: g ? g.uri : null }; }),
    searchCases: SEARCH_CASES.map(([q, results]) => { const g = music.pickSearchResult(q, results); return { query: q, results, uri: g ? g.uri : null }; })
  };
  fs.writeFileSync(path.join(__dirname, '..', 'fixtures', 'music.json'), JSON.stringify(out, null, 2));
});
