# configVersion: changing a default without changing anyone's Mac

## The problem

Every setting in `~/.consigliere/config.json` has a default, used when the key is missing. A config written
by an older build may not have a key, either because the key did not exist then or because it was never
written down. If a default changes, that old config quietly changes with it. Nobody chose that change.

Until 14 December 2026 the defaults were Adi's own: links opened in Search, the Mac listened for Indian English,
the jobs list had "work" and "general" folders and smart sorting, and the built-in catalog had Steam, Duolingo,
LinkedIn and so on. Version 1 makes them neutral for strangers, and his Mac must behave exactly as before.

## How it works

`config.json` has a number, `configVersion`.

- **No file at all** is a new install. It gets the new neutral defaults and the current `configVersion`.
- **A file with no `configVersion`, or an older one**, was written by an older build. Before it is read,
  `ConfigMigration.migrate` writes the OLD default into it for every key whose default has changed since its
  version, **but only where the key is missing**. A value the person set is never touched. Then it sets
  `configVersion` to the current number, and `ConfigStore.load` writes the file back once.
- **A file at the current version (or newer)** is left exactly as it is.

So a missing key means "the default of the version this file says it is". Running the migration twice does
the same as running it once.

It works on the raw JSON, before `Config` is decoded, because decoding fills a missing key with the new default
and after that "missing" and "chosen" look the same.

### What version 1 changed (and pins into older files)

| Key | Old default (pinned) | New default |
|---|---|---|
| `browser` | `com.officecommun.search` (Search) | `""`: the Mac's default browser |
| `speechLocale` | `en-IN` | `""`: the Mac's own language and region |
| `gnani.language` | `en-IN` | `""`: the Mac's own language and region |
| `jobs.openListAt` | `10:00` | `""`: the list never opens by itself |
| `jobs.groups` | `["work", "general"]` | `[]`: one plain list |
| `jobs.smart` | `true` | `false`: job titles stay on the Mac |
| `catalog` (whole list) | `defaults/catalog-v0.json` | `defaults/catalog.json` |

The catalog is pinned only when a file has no `catalog` at all, which is rare: the app writes the full list
into config.json, so an existing install already keeps every entry it has. `defaults/catalog-v0.json` is
frozen. Never edit it.

## Adding the next migration

1. Change the default in `reference-js/config.js`'s `NEUTRAL_DEFAULTS` (or add the key).
2. Bump `CONFIG_VERSION` to 2, and add a step `{ to: 2, run: ... }` to `STEPS` that pins the version-1 value
   of each changed key with `pin(config, { ... })`. Do not edit the version-1 step: it describes the past.
3. Add hand-written cases to `reference-js/config.test.js` (an old file, a file that already set the key, a
   new install, migrating twice), then run `node --test reference-js/*.test.js`. That rewrites
   `fixtures/config.json`.
4. In Swift: bump `ConfigMigration.currentVersion`, add `if from < 2 { ... }` after the version-1 step, and
   change the default in `Config.swift` (both the `init` default and the `init(from:)` fallback).
5. Run `swift test`. `ConfigMigrationTests` must reproduce the fixture.
