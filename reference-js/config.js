/*
 * Consigliere config migration: neutral defaults for strangers, without changing anything for an old config.
 *
 * The problem. A setting that is missing from config.json takes its default. Until 14 December 2026 the
 * defaults were Adi's own (his browser, Indian English, his two job folders...). Changing a default would
 * quietly change every old config that never wrote that key down. So defaults cannot just be edited.
 *
 * The fix. config.json carries a number, "configVersion". A file with no number (or an older one) was written
 * by an older build. Before it is read, every key whose default has changed since its version is written into
 * it with the OLD default, but only where the key is missing: a value the person chose always stays. Then the
 * number is set to the current version. A brand-new install (no file at all) gets the new neutral defaults.
 *
 * This is a pure function on the parsed JSON, ported to Swift as ConfigMigration.swift; fixtures/config.json
 * keeps the two in step. See docs/CONFIG_MIGRATION.md for how to add the next migration.
 */
(function (root) {
  'use strict';

  var CONFIG_VERSION = 1;

  // What a missing key meant in a config written before configVersion existed (version 0). Only the keys
  // whose default changed are here. The catalog is pinned too, from defaults/catalog-v0.json, passed in.
  var VERSION_0_DEFAULTS = {
    browser: 'com.officecommun.search',   // Search, Adi's browser
    speechLocale: 'en-IN',
    gnani: { language: 'en-IN' },
    jobs: { openListAt: '10:00', groups: ['work', 'general'], smart: true }
  };

  // The same keys as a new install has them now. "" for browser and the two languages means "whatever this
  // Mac uses" (the app resolves it); openListAt "" means the list never opens by itself.
  var NEUTRAL_DEFAULTS = {
    browser: '',
    speechLocale: '',
    gnani: { language: '' },
    jobs: { openListAt: '', groups: [], smart: false }
  };

  function isMissing(v) { return v === undefined || v === null; }
  function isObject(v) { return v !== null && typeof v === 'object' && !Array.isArray(v); }
  function clone(v) { return JSON.parse(JSON.stringify(v)); }

  // Writes each default into `target` where the key is missing, going into nested objects. A nested object
  // that is missing is created; one that is there but is not an object is left alone (it would not load
  // before either, and it is not ours to fix).
  function pin(target, defaults) {
    Object.keys(defaults).forEach(function (key) {
      var value = defaults[key];
      if (isObject(value)) {
        if (isMissing(target[key])) target[key] = {};
        if (isObject(target[key])) pin(target[key], value);
      } else if (isMissing(target[key])) {
        target[key] = clone(value);
      }
    });
  }

  // The version a parsed config says it is. No number, or something that is not a whole number: 0.
  function versionOf(raw) {
    var v = raw && raw.configVersion;
    return (typeof v === 'number' && Number.isInteger(v) && v >= 0) ? v : 0;
  }

  // One step per version, in order. Step `to: n` brings a version n-1 config up to version n.
  var STEPS = [
    { to: 1, run: function (config, version0Catalog) {
      pin(config, VERSION_0_DEFAULTS);
      if (isMissing(config.catalog)) config.catalog = clone(version0Catalog);
    } }
  ];

  /**
   * raw:             the parsed config.json, or null when there is no file (a brand-new install)
   * version0Catalog: the built-in catalog of version 0 (defaults/catalog-v0.json)
   * Returns a new object; `raw` is never changed. A config already at (or past) the current version comes
   * back unchanged, so running this twice is the same as running it once.
   */
  function migrateConfig(raw, version0Catalog) {
    if (isMissing(raw)) return { configVersion: CONFIG_VERSION };
    var from = versionOf(raw);
    var config = clone(raw);
    if (from >= CONFIG_VERSION) return config;
    STEPS.forEach(function (step) {
      if (step.to > from) step.run(config, version0Catalog);
    });
    config.configVersion = CONFIG_VERSION;
    return config;
  }

  // What the app ends up using for the keys above, reading `raw` the way a build with these `defaults` does:
  // a missing key takes the default. Used by the tests to show old and new builds agree.
  function effective(raw, defaults, defaultCatalog) {
    var config = clone(raw || {});
    pin(config, defaults);
    if (isMissing(config.catalog)) config.catalog = clone(defaultCatalog);
    return {
      browser: config.browser,
      speechLocale: config.speechLocale,
      gnaniLanguage: config.gnani.language,
      jobs: { openListAt: config.jobs.openListAt, groups: config.jobs.groups, smart: config.jobs.smart },
      catalog: config.catalog
    };
  }

  var api = {
    CONFIG_VERSION: CONFIG_VERSION,
    VERSION_0_DEFAULTS: VERSION_0_DEFAULTS,
    NEUTRAL_DEFAULTS: NEUTRAL_DEFAULTS,
    migrateConfig: migrateConfig,
    versionOf: versionOf,
    effective: effective
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.ConsigliereConfig = api;
})(typeof self !== 'undefined' ? self : this);
