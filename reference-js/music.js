/*
 * Consigliere music: turning what was typed or said after "play" into the right thing to play.
 *
 * Why this exists (6 December 2026): "play slipknot on spotify" searched Spotify for the words
 * "slipknot on spotify", found an unrelated artist, and played them. Two fixes live here:
 *
 *   cleanQuery     drops the words around a name that only say *how* to play it ("on spotify", "the song")
 *   pickFromLibrary  looks in his own playlists, artists, albums and songs first: his music is often not an
 *                  artist's name ("gym heavy" is a playlist of his)
 *   pickSearchResult  when Spotify's search answers, only takes a result whose name actually matches
 *
 * Plain functions, no network. Items are { name, kind, uri, artist? } with kind one of
 * "playlist", "artist", "album", "track".
 */
(function (root) {
  'use strict';

  function normalize(s) {
    return String(s || '').toLowerCase().replace(/[^a-z0-9]/g, '');
  }
  function words(s) {
    return String(s || '').toLowerCase().split(/[^a-z0-9]+/).filter(Boolean);
  }

  // Said at the end: "on spotify", "in spotify", "from spotify", "spotify", "please".
  var TRAILING = /\s+(?:(?:on|in|from|with|using|through|via)\s+)?spotify\s*$|\s+please\s*$/i;
  // Said at the start: "the song", "song", "songs by", "music by", "something by", "some".
  var LEADING = /^\s*(?:the\s+song|song|the\s+album|album|the\s+playlist|playlist|songs?\s+by|music\s+by|something\s+by|anything\s+by|some)\s+/i;

  /** What is left of the words once the "how" is taken off. Keeps his own capitals and spacing otherwise. */
  function cleanQuery(text) {
    var q = String(text || '').trim();
    var before;
    do {
      before = q;
      q = q.replace(TRAILING, '').replace(LEADING, '').trim();
    } while (q !== before);
    // "duality by slipknot" searches better as "duality slipknot"; the word "by" only gets in the way.
    q = q.replace(/\s+by\s+/i, ' ');
    return q.trim();
  }

  // Words too common to count as "sharing a word": "on" must not tie "slipknot on" to "B's On The Table".
  var SMALL = ['the', 'and', 'for', 'you', 'feat', 'with', 'from', 'this', 'that', 'live', 'remix', 'version'];
  function isSmallWord(w) { return w.length < 3 || SMALL.indexOf(w) >= 0; }

  // When names tie, a playlist of his is the likeliest meaning, then an artist, an album, a song.
  var KIND_ORDER = { playlist: 0, artist: 1, album: 2, track: 3 };

  function rank(item) { return KIND_ORDER[item.kind] === undefined ? 9 : KIND_ORDER[item.kind]; }

  /**
   * The best match in his own library, or null.
   *   1. a name that is exactly the query ("gym heavy" = "gym, heavy": punctuation and case do not count)
   *   2. a name containing every word of the query as whole words, when the query is at least 4 letters
   *      ("late night" finds "late night drive"); the shortest such name wins, so the closest one
   */
  function pickFromLibrary(query, items) {
    var want = normalize(query);
    if (!want) return null;
    var list = (items || []).filter(function (i) { return i && i.name; });

    var exact = list.filter(function (i) { return normalize(i.name) === want; });
    if (exact.length) {
      exact.sort(function (a, b) { return rank(a) - rank(b); });
      return exact[0];
    }

    if (want.length < 4) return null;
    var qWords = words(query);
    var covering = list.filter(function (i) {
      var have = words(i.name);
      return qWords.every(function (w) { return have.indexOf(w) >= 0; });
    });
    if (!covering.length) return null;
    covering.sort(function (a, b) {
      return (normalize(a.name).length - normalize(b.name).length) || (rank(a) - rank(b));
    });
    return covering[0];
  }

  /**
   * Spotify's search answers with lists of artists, tracks, albums and playlists, best first. Which to play:
   *   - an artist whose name is exactly the query ("slipknot")
   *   - a song whose name and artist together hold every word ("duality slipknot")
   *   - a song whose name is exactly the query ("duality")
   *   - an album or playlist whose name is exactly the query
   *   - otherwise the first song, as Spotify ranked it, but only if its name shares a word with the query;
   *     playing something unrelated is worse than saying nothing was found
   */
  function pickSearchResult(query, results) {
    var r = results || {};
    var want = normalize(query);
    var qWords = words(query);
    if (!want) return null;
    var artists = (r.artists || []).filter(Boolean);
    var tracks = (r.tracks || []).filter(Boolean);
    var albums = (r.albums || []).filter(Boolean);
    var playlists = (r.playlists || []).filter(Boolean);

    var artist = artists.filter(function (a) { return normalize(a.name) === want; })[0];
    if (artist) return artist;

    var both = tracks.filter(function (t) {
      var have = words(t.name + ' ' + (t.artist || ''));
      return qWords.length > 1 && qWords.every(function (w) { return have.indexOf(w) >= 0; });
    })[0];
    if (both) return both;

    var song = tracks.filter(function (t) { return normalize(t.name) === want; })[0];
    if (song) return song;

    var named = albums.concat(playlists).filter(function (x) { return normalize(x.name) === want; })[0];
    if (named) return named;

    var first = tracks[0];
    if (first) {
      var have = words(first.name + ' ' + (first.artist || ''));
      if (qWords.some(function (w) { return !isSmallWord(w) && have.indexOf(w) >= 0; })) return first;
    }
    return null;
  }

  var api = { cleanQuery: cleanQuery, pickFromLibrary: pickFromLibrary, pickSearchResult: pickSearchResult };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ConsigliereMusic = api;
})(typeof self !== 'undefined' ? self : this);
