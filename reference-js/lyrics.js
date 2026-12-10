/*
 * Consigliere lyrics: the words of the song Spotify is playing, each line lit up as it is sung.
 *
 * Where the words come from: LRCLIB (lrclib.net), a free and open database of lyrics. No account, no key.
 * The app asks it with the song's title, artist, album and length; nothing else about the person is sent.
 * Spotify's own lyrics are not used: they are only reachable with a browser login cookie, against its terms.
 *
 * This file is only the thinking part, with no internet:
 *   parse(lrc)            "[01:23.45] some words" lines  ->  [{ t: 83450, text: "some words" }] (milliseconds)
 *   lineAt(lines, ms)     which line is being sung at that moment (-1 before the first)
 *   cleanTitle(title)     "Song - Remastered 2011" -> "Song", for the second, looser search
 *   pick(records, ms)     LRCLIB's answers -> the one that really is this song, turned into lyrics
 *
 * Times are whole milliseconds, so JavaScript and Swift agree to the digit.
 */
(function (root) {
  'use strict';

  /** An answer whose length is further than this from the song's is another recording. */
  var LENGTH_SLACK_MS = 3000;

  // [mm:ss], [mm:ss.x], [mm:ss.xx], [mm:ss.xxx]; some files write [mm:ss:xx].
  var STAMP = /\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]/g;
  var OFFSET = /^\s*\[offset:\s*([+-]?\d+)\s*\]\s*$/i;

  function stampToMs(min, sec, frac) {
    var ms = 0;
    if (frac) {
      // ".5" is half a second, ".05" a twentieth, ".005" five milliseconds.
      ms = Math.round(parseInt(frac, 10) * Math.pow(10, 3 - frac.length));
    }
    return parseInt(min, 10) * 60000 + parseInt(sec, 10) * 1000 + ms;
  }

  /**
   * Timed lyrics ("LRC") into a list sorted by time. A line with several stamps (a chorus written once)
   * appears once per stamp. Lines with a stamp and no words are kept, empty: they mark a pause, so the
   * last words do not stay lit through a long solo. Tags like [ar: …] are skipped; [offset: ±ms] is applied
   * (a positive offset means the words come earlier).
   */
  function parse(lrc) {
    var lines = [];
    var offset = 0;
    var order = 0;
    String(lrc || '').split(/\r?\n/).forEach(function (line) {
      var raw = line.replace(/^\s+/, '');
      var off = raw.match(OFFSET);
      if (off) { offset = parseInt(off[1], 10); return; }
      var stamps = [];
      var m;
      var end = 0;
      STAMP.lastIndex = 0;
      // Only stamps at the very start of the line count; the words are whatever follows them.
      while ((m = STAMP.exec(raw)) !== null && m.index === end) {
        stamps.push(stampToMs(m[1], m[2], m[3]));
        end = STAMP.lastIndex;
        while (raw.charAt(end) === ' ' && raw.charAt(end + 1) === '[') end++;
        STAMP.lastIndex = end;
      }
      if (!stamps.length) return;
      var text = raw.slice(end).trim();
      stamps.forEach(function (t) { lines.push({ t: t, text: text, order: order++ }); });
    });
    lines.forEach(function (l) { l.t = Math.max(0, l.t - offset); });
    lines.sort(function (a, b) { return a.t - b.t || a.order - b.order; });
    // Leading pauses say nothing useful.
    while (lines.length && lines[0].text === '') lines.shift();
    return lines.map(function (l) { return { t: l.t, text: l.text }; });
  }

  /** The line being sung at `ms`: the last one that has started. -1 before the first. */
  function lineAt(lines, ms) {
    var lo = 0, hi = lines.length - 1, found = -1;
    while (lo <= hi) {
      var mid = (lo + hi) >> 1;
      if (lines[mid].t <= ms) { found = mid; lo = mid + 1; } else { hi = mid - 1; }
    }
    return found;
  }

  // What Spotify adds to a title that lyric sites leave out.
  var DASH_EXTRA = /\s+-\s+.*\b(remaster(ed)?|version|edit|mix|mono|stereo|live|demo|bonus|acoustic|single|deluxe|anniversary|recorded)\b.*$/i;
  var BRACKET_EXTRA = /\s*[\(\[][^\)\]]*\b(feat\.?|ft\.?|featuring|with|remaster(ed)?|version|edit|mono|stereo|bonus)\b[^\)\]]*[\)\]]/gi;

  /** "Song - Remastered 2011" or "Song (feat. Someone)" -> "Song". Never returns empty. */
  function cleanTitle(title) {
    var t = String(title || '').trim();
    var cleaned = t.replace(DASH_EXTRA, '').replace(BRACKET_EXTRA, '').replace(/\s+/g, ' ').trim();
    return cleaned || t;
  }

  /** One LRCLIB record into lyrics: timed if it can, plain words if not, or a note that it has none. */
  function toLyrics(record) {
    if (!record) return { kind: 'none' };
    if (record.syncedLyrics) {
      var lines = parse(record.syncedLyrics);
      if (lines.length) return { kind: 'synced', lines: lines };
    }
    if (record.plainLyrics && String(record.plainLyrics).trim()) {
      var text = String(record.plainLyrics).split(/\r?\n/).map(function (s) { return s.trim(); });
      while (text.length && text[text.length - 1] === '') text.pop();
      while (text.length && text[0] === '') text.shift();
      return { kind: 'plain', text: text };
    }
    if (record.instrumental) return { kind: 'instrumental' };
    return { kind: 'none' };
  }

  function rank(kind) { return kind === 'synced' ? 0 : kind === 'plain' ? 1 : kind === 'instrumental' ? 2 : 3; }

  /**
   * LRCLIB's answers (one from its exact lookup, or several from a search) -> the best lyrics for a song
   * `durationMs` long. Only answers within LENGTH_SLACK_MS of that length count (a live or extended
   * version has other timings); when the length is unknown (0), every answer counts. Timed beats plain
   * beats "instrumental"; then the closest length; then the first.
   */
  function pick(records, durationMs) {
    var best = null;
    (records || []).forEach(function (r, i) {
      if (!r) return;
      var gap = 0;
      if (durationMs > 0 && typeof r.duration === 'number') {
        gap = Math.abs(Math.round(r.duration * 1000) - durationMs);
        if (gap > LENGTH_SLACK_MS) return;
      }
      var lyrics = toLyrics(r);
      if (lyrics.kind === 'none') return;
      var score = [rank(lyrics.kind), gap, i];
      if (!best || score[0] < best.score[0] || (score[0] === best.score[0] && (score[1] < best.score[1] ||
          (score[1] === best.score[1] && score[2] < best.score[2])))) {
        best = { score: score, lyrics: lyrics };
      }
    });
    return best ? best.lyrics : { kind: 'none' };
  }

  var api = { LENGTH_SLACK_MS: LENGTH_SLACK_MS, parse: parse, lineAt: lineAt, cleanTitle: cleanTitle, toLyrics: toLyrics, pick: pick };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ConsigliereLyrics = api;
})(typeof self !== 'undefined' ? self : this);
