# Contributing

Consigliere was made for one person and is shared as it is. Changes are welcome, but read this first: the app has a short list of rules that decide what gets in. A change that breaks one of them will not be merged, however good it is.

Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).

## The rules of the product

1. **The action happens first.** The line, the sound and the voice come after and never delay it.
2. **Fast.** Under 1.5 seconds from Enter to the thing being open. A change that makes it slower is a bug.
3. **Nothing to memorise.** The box matches *names*. There is no command language. Anything that is not "open a thing" is a gesture, a hotkey, or a tool that is itself just a name (`timer 10`, `note buy strings`).
4. **He never speaks first.** Voice and sound only answer something the person just did, or something they asked to be told (a timer ending). The character never leaves the notch on his own.
5. **One character, nothing more.** No streaks, no dashboards, no watching the screen or what is typed. Anything that sends data off the Mac is an exception that has to be chosen, and is listed in `PRIVACY.md`.

The full version, with the dated reasons behind each exception, is "Rules of the product" in [`CLAUDE.md`](CLAUDE.md) (written for AI coding assistants, readable by anyone), and the history is in [`docs/DECISIONS.md`](docs/DECISIONS.md).

## What you need

- A Mac with macOS 13 or later. A MacBook with a notch shows the full thing; anywhere else it appears as a small floating pill.
- Xcode (the full app, not only the command-line tools).
- Node.js, for the reference tests (`brew install node`).
- Python 3, only to run the generators below (macOS has it once Xcode's command-line tools are installed).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). The Xcode project is not kept in git: XcodeGen makes it from `App/project.yml` every time, and neither CI nor anything else commits it.

## Building

```bash
scripts/install.sh              # makes the project, builds a Release copy, signs it, installs and starts it
```

Or, to work in Xcode:

```bash
cd App && xcodegen generate     # run it after every pull, and after changing project.yml or adding a file
open Consigliere.xcodeproj      # then build and run the "Consigliere" scheme
```

`DAY_ONE.md` walks through a fresh Mac step by step, including the permissions macOS will ask for.

## How the tests work

Behaviour is written once, in plain JavaScript, and checked twice:

```
reference-js/*.js  --(node --test)-->  hand-written expectations pass  -->  writes fixtures/*.json
Sources/ConsigliereCore/*.swift  --(swift test)-->  must reproduce fixtures/*.json exactly
```

Run both from the repo root:

```bash
node --test reference-js/*.test.js   # the specification; also rewrites fixtures/
swift test                           # the Swift brain against those fixtures
```

The rules:

- **If a Swift test fails, the Swift is wrong.** Fix the Swift.
- **Never edit a file in `fixtures/` by hand.** The JavaScript tests write them.
- **To change behaviour,** change `reference-js/` first and update its hand-written expectations. Then run `node --test reference-js/*.test.js`, which rewrites the fixtures. Then bring the Swift into line until `swift test` passes. Commit the fixtures with the change.
- CI fails if the committed fixtures differ from what the JavaScript writes, so a forgotten fixture shows up there.

Which language a new piece of logic starts in:

- **JavaScript first** for anything that decides **what opens** or **what is planned**. `reference-js/` is already the specification for the matcher, stash, lines, timer reading, reminder and note parsing, jobs, smart sorting, config and catalog migration, music words, lyrics, script commands and tap detection; keep it that way.
- **Swift only** for platform glue that decides neither: Gnani's file format and web API (`GnaniTests`), the tool registry (`ToolsTests`), when to look at the jobs again (`JobsScheduleTests`, which checks it against the JavaScript-defined `shouldOpenList`). Test it in Swift directly; there is no fixture.
- Code that only talks to macOS (windows, timers, AppleScript) stays in `App/` and is checked by hand on a Mac.

Some files are generated. Edit the source, then run the generator:

| Generated | Edit this | Then run |
|---|---|---|
| `Sources/ConsigliereCore/DefaultCatalog.swift` | `defaults/catalog.json` | `python3 scripts/gen_default_catalog.py` |
| `App/Consigliere/Resources/lines.json` | `defaults/lines.json` (or `scripts/build_lines.py`) | `python3 scripts/sync_app_resources.py` |
| the bundled dragon's PNGs | `scripts/make_sprites.py` | `python3 scripts/make_sprites.py` |
| the interface sounds | `scripts/make_sounds.py` | `python3 scripts/make_sounds.py` |

## How the code is written

- **Comments explain why, in plain words.** The owner of this code is learning from it. A comment that says what the next line does is not needed; one that says why it is done this way is.
- **Logic belongs in `ConsigliereCore`** (`Sources/ConsigliereCore/`). It uses Foundation only, has no UI, no network and no clock or randomness of its own (they are passed in), so it can be tested without a Mac's screen. The app target in `App/Consigliere/` stays thin.
- **Views do no work.** They read `NotchModel` and call the closures on it. `Brain.swift` is the only class that knows about all the others.
- **Secrets go in the Keychain** (`AskClient.Keychain`), never in a file or a log. That covers the Ask keys, the Gnani key, the Spotify keys and token, and passwords your own commands ask for.
- **Anything that sends data off the Mac** must be listed in `PRIVACY.md`, with what is sent, when, and how to switch it off.
- **No polling when an event will do.** A timer that wakes the app all day costs battery for nothing. Prefer a notification (wake, screen change, an app hiding) or one timer set for the next moment that matters. Every timer that still repeats is listed, with its reason, in "Timers and events" in `docs/ARCHITECTURE.md`; add yours there.
- **The notch library is vendored, not forked** (`App/Vendor/DynamicNotchKit`). Read `App/Vendor/DynamicNotchKit/PATCHES.md` before changing it, and add every change you make to that list.
- `docs/GUIDE.md` is the user manual. If your change alters what the user sees, update the guide in the same change. Dated decisions and history go in `docs/DECISIONS.md`, not in the guide.

## Proposing a change

1. **For anything bigger than a bug fix, open an issue first** (there are forms for a bug and for an idea) and say what you want to change and why. New features usually go on the [parked list](docs/GUIDE.md#ideas-that-are-parked) at the end of `docs/GUIDE.md` rather than straight into the app.
2. Fork, branch, and make the change. Keep it to one thing.
3. Run `node --test reference-js/*.test.js` and `swift test`, and build the app.
4. Open a pull request. Its template asks what changed, why, and how you checked it on a Mac. If you could not run it on a Mac, say so.
5. If people will notice the change, add a line for it at the top of `CHANGELOG.md`; it gets filed under the next version when that is released.

CI runs on every pull request (`.github/workflows/ci.yml`): all the JavaScript tests, a check that the committed fixtures match what the JavaScript writes, `swift test`, a full build of the app, and the install script in build-only mode. Any red step fails the run.

Security problems: see [`SECURITY.md`](SECURITY.md), not the issue tracker.

By contributing you agree that your contribution is released under the project's licence, GPL-3.0 (`LICENSE`).
