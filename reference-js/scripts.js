/*
 * Consigliere script commands: his own small programs in ~/.consigliere/commands, run by name from the box.
 * Borrowed from Alfred's Script Filter (the JSON list it prints) and Raycast's manifest (a folder with
 * manifest.json and preferences). See docs/COMMANDS.md.
 *
 * This file holds everything that needs no Mac: what to run with which words (core.plan makes the plan),
 * reading what the program printed, the check that only files inside the commands folder run, reading a
 * manifest, and the environment variables its preferences become. The app runs the program.
 * The Swift package ports this file (Scripts.swift); fixtures/scripts.json keeps the two in step.
 *
 * Why it is careful:
 *  - Nothing outside the commands folder may run, even through a symbolic link (checkPath).
 *  - A program that prints too much, prints nonsense, or hangs, gives a short line, never a frozen notch.
 */
(function (root) {
  'use strict';

  var core = typeof require === 'function' ? require('./core.js') : root.ConsigliereCore;

  var LIMITS = {
    /** A program that has not finished after this long is stopped. */
    timeoutMs: 5000,
    /** Only this much of what it prints is read (in characters, counted as Unicode code points). */
    maxOutputChars: 20000,
    /** His line: the first line it printed, cut to this length. */
    maxLineChars: 200,
    /** At most this many rows on the chooser. */
    maxItems: 20,
    /** A row's title and subtitle are cut to this length. */
    maxTitleChars: 120
  };
  var MODES = ['no-view', 'list'];
  var PREF_TYPES = ['text', 'password', 'checkbox'];
  var ENV_PREFIX = 'CONSIGLIERE_PREF_';
  var OUTSIDE = 'only files inside the commands folder may run';

  // Only spaces, tabs and line breaks are trimmed, so the Swift port trims exactly the same characters.
  function trimSpace(text) {
    return String(text).replace(/^[ \t\r\n]+|[ \t\r\n]+$/g, '');
  }

  /** Cut to `max` code points, the last one an ellipsis. */
  function clip(text, max) {
    var points = Array.from(text);
    return points.length > max ? points.slice(0, max - 1).join('') + '…' : text;
  }

  /** The first line that is not blank, trimmed; '' when there is none. */
  function firstLine(text) {
    var lines = String(text || '').split('\n');
    for (var i = 0; i < lines.length; i++) {
      var line = trimSpace(lines[i]);
      if (line) return line;
    }
    return '';
  }

  function isObject(value) {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
  }

  /**
   * What the program printed, read as one of:
   *   { type: 'items', items: [{ title, subtitle, arg }] }   Alfred-style JSON: {"items":[{"title","subtitle","arg"}]}
   *   { type: 'line', text }                                  plain text: its first line is his line
   *   { type: 'empty' }                                       nothing (or a list with no usable rows)
   *   { type: 'error', text }                                 JSON that could not be read
   * `mode` is the manifest's: 'no-view' never shows a list, so its output is always read as plain text.
   * Anything else ('list', or undefined for a catalog entry) shows a list when the output is JSON.
   */
  function parseOutput(stdout, mode) {
    var text = String(stdout == null ? '' : stdout);
    var points = Array.from(text);
    var cut = points.length > LIMITS.maxOutputChars;
    if (cut) text = points.slice(0, LIMITS.maxOutputChars).join('');
    var trimmed = trimSpace(text);
    if (!trimmed) return { type: 'empty' };
    if (mode !== 'no-view' && trimmed.charAt(0) === '{') return parseItems(trimmed, cut);
    return { type: 'line', text: clip(firstLine(trimmed), LIMITS.maxLineChars) };
  }

  function parseItems(text, cut) {
    var data;
    try {
      data = JSON.parse(text);
    } catch (e) {
      return { type: 'error', text: cut ? 'it printed too much' : 'it printed broken JSON' };
    }
    if (!isObject(data) || !Array.isArray(data.items)) return { type: 'error', text: 'its JSON has no "items" list' };
    var items = [];
    data.items.forEach(function (item) {
      if (items.length >= LIMITS.maxItems) return;
      if (!isObject(item) || typeof item.title !== 'string') return;
      var title = trimSpace(item.title);
      if (!title) return;
      var subtitle = typeof item.subtitle === 'string' ? trimSpace(item.subtitle) : '';
      var arg = typeof item.arg === 'string' && trimSpace(item.arg) ? trimSpace(item.arg) : title;
      items.push({ title: clip(title, LIMITS.maxTitleChars), subtitle: clip(subtitle, LIMITS.maxTitleChars), arg: arg });
    });
    return items.length ? { type: 'items', items: items } : { type: 'empty' };
  }

  /**
   * How a run went, from what the app saw: { exitCode, stdout, stderr, timedOut }.
   * A program that hung or failed gives an error with the first line of what it complained about.
   */
  function outcome(run, mode) {
    if (run.timedOut) return { type: 'error', text: 'it took longer than ' + (LIMITS.timeoutMs / 1000) + ' seconds' };
    if (run.exitCode !== 0) {
      var why = firstLine(run.stderr) || firstLine(run.stdout);
      return { type: 'error', text: why ? clip(why, LIMITS.maxLineChars) : 'it stopped with code ' + run.exitCode };
    }
    return parseOutput(run.stdout, mode);
  }

  /** The line shown when a command did not work: "weather: it took longer than 5 seconds". */
  function failureLine(name, text) {
    return name + ': ' + text;
  }

  /** A row picked on the chooser: a web address opens, anything else is copied. */
  function choose(item) {
    var arg = item.arg;
    if (/^https?:\/\//i.test(arg)) return { type: 'openURL', url: arg };
    return { type: 'copy', text: arg };
  }

  /**
   * The only check between a name in the config and a program running: is the file really inside the commands
   * folder? `realpath(path)` resolves every symbolic link and "..", or returns null when nothing is there
   * (the app hands in the system's realpath; tests hand in a table). Returns { ok: true, path } or { ok: false, problem }.
   */
  function checkPath(folder, target, realpath) {
    var name = typeof target === 'string' ? trimSpace(target) : '';
    if (!name) return { ok: false, problem: 'no file named' };
    if (name.charAt(0) === '/' || name.charAt(0) === '~' || name.indexOf('\u0000') >= 0) return { ok: false, problem: OUTSIDE };
    var base = String(folder).replace(/\/+$/, '');
    var top = realpath(base);
    if (!top) return { ok: false, problem: 'there is no commands folder' };
    var real = realpath(base + '/' + name);

    if (!real) return { ok: false, problem: 'no file called ' + name + ' in the commands folder' };
    if (real.indexOf(top.replace(/\/+$/, '') + '/') !== 0) return { ok: false, problem: OUTSIDE };
    return { ok: true, path: real };
  }

  function bad(problem) {
    return { ok: false, problem: problem };
  }

  /**
   * A command folder's manifest.json:
   *   { "name": "Weather", "aliases": ["w"], "takesWords": true, "mode": "list", "run": "weather.sh",
   *     "preferences": [{ "key": "city", "title": "City", "type": "text", "default": "Berlin" }] }
   * Returns { ok: true, command } or { ok: false, problem } with a problem he can act on.
   * Preference defaults are kept as text; a checkbox's is "true" or "false".
   */
  function parseManifest(text, folder) {
    var data;
    try {
      data = JSON.parse(String(text));
    } catch (e) {
      return bad('manifest.json is not valid JSON');
    }
    if (!isObject(data)) return bad('manifest.json must be one object');
    if (typeof data.name !== 'string' || !trimSpace(data.name)) return bad('"name" is missing');
    var display = trimSpace(data.name);

    var aliases = [];
    if (data.aliases !== undefined) {
      if (!Array.isArray(data.aliases) || data.aliases.some(function (a) { return typeof a !== 'string'; })) {
        return bad('"aliases" must be a list of words');
      }
      aliases = data.aliases.map(trimSpace).filter(Boolean).map(function (a) { return a.toLowerCase(); });
    }

    var takesWords = false;
    if (data.takesWords !== undefined) {
      if (typeof data.takesWords !== 'boolean') return bad('"takesWords" must be true or false');
      takesWords = data.takesWords;
    }

    var mode = 'no-view';
    if (data.mode !== undefined) {
      if (MODES.indexOf(data.mode) < 0) return bad('"mode" must be "no-view" or "list"');
      mode = data.mode;
    }

    if (typeof data.run !== 'string' || !trimSpace(data.run)) return bad('"run" is missing');
    var run = trimSpace(data.run);
    if (run.charAt(0) === '/' || run.charAt(0) === '~' || run.split('/').indexOf('..') >= 0) {
      return bad('"run" must name a file in the command\'s own folder');
    }

    var preferences = [];
    if (data.preferences !== undefined) {
      if (!Array.isArray(data.preferences)) return bad('"preferences" must be a list');
      var seen = {};
      for (var i = 0; i < data.preferences.length; i++) {
        var p = data.preferences[i];
        var which = 'preference ' + (i + 1);
        if (!isObject(p)) return bad(which + ' must be an object');
        if (typeof p.key !== 'string' || !/^[A-Za-z][A-Za-z0-9_]*$/.test(p.key)) {
          return bad(which + ' needs a "key" made of letters, digits and _');
        }
        var upper = p.key.toUpperCase();
        if (seen[upper]) return bad('two preferences are called ' + p.key);
        seen[upper] = true;
        var type = p.type === undefined ? 'text' : p.type;
        if (PREF_TYPES.indexOf(type) < 0) return bad(p.key + ': "type" must be text, password or checkbox');
        var title = typeof p.title === 'string' && trimSpace(p.title) ? trimSpace(p.title) : p.key;
        var given = p['default'];
        var value;
        if (type === 'checkbox') {
          if (given !== undefined && typeof given !== 'boolean') return bad(p.key + ': "default" must be true or false');
          value = given === true ? 'true' : 'false';
        } else {
          if (given !== undefined && typeof given !== 'string') return bad(p.key + ': "default" must be text');
          value = given === undefined ? '' : given;
        }
        preferences.push({ key: p.key, title: title, type: type, 'default': value });
      }
    }

    return {
      ok: true,
      command: {
        folder: folder, name: display.toLowerCase(), display: display, aliases: aliases,
        takesWords: takesWords, mode: mode, run: run, preferences: preferences
      }
    };
  }

  /** The catalog entry a manifest command becomes: the box matches it like any of his things. */
  function manifestEntry(command) {
    return {
      name: command.name, display: command.display, aliases: command.aliases, kind: 'script',
      target: command.folder + '/' + command.run, takesWords: command.takesWords
    };
  }

  /**
   * The environment variables for a run: CONSIGLIERE_PREF_<KEY> for every preference, from the values he set
   * (`values`, by key, as text) or else the defaults. A checkbox is always "true" or "false".
   */
  function prefEnv(command, values) {
    values = values || {};
    var env = {};
    command.preferences.forEach(function (p) {
      var set = Object.prototype.hasOwnProperty.call(values, p.key) && typeof values[p.key] === 'string';
      var value = set ? values[p.key] : p['default'];
      if (p.type === 'checkbox') value = value === 'true' ? 'true' : 'false';
      env[ENV_PREFIX + p.key.toUpperCase()] = value;
    });
    return env;
  }

  var api = {
    LIMITS: LIMITS, ENV_PREFIX: ENV_PREFIX, splitWords: core.splitWords, parseOutput: parseOutput, outcome: outcome,
    failureLine: failureLine, choose: choose, checkPath: checkPath, parseManifest: parseManifest,
    manifestEntry: manifestEntry, prefEnv: prefEnv
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ConsigliereScripts = api;
})(typeof self !== 'undefined' ? self : this);
