# Read this first

You are picking up **Consigliere**, a Mac app that lives in the MacBook notch: type or say the name of a thing and it opens, drag something onto the notch and it is saved, click the notch and one saved thing comes back, and an Italian-accented voice says a short line after each action. Since version 2 he also keeps the day's **jobs** (a to-do list where every job knows what to open), lives in the notch as a small **character** whose head waits in the menu bar and moves while a job is due, keeps a **diary** in Apple Notes, and plays music by name. It was designed and written for one person, Adi, who is a self-taught builder with no computer-science background. Explain things to him in plain language, teach as you go, and be honest rather than flattering. He asked for that explicitly.

## Updating the app on Adi's Mac

After pushing a change, wait for the CI run to pass, then Adi runs `~/Code/consigliere/scripts/install.sh`, which pulls, makes the Xcode project with XcodeGen, builds a Release copy, signs it, installs it in /Applications and relaunches it. The Xcode project is not in git (since 14 December 2026) and CI does not commit it: always make it with `cd App && xcodegen generate` (`install.sh` does this itself). Releases for other people: push a `v*` tag (`docs/RELEASING.md`).

## The single most important fact

**Consigliere runs on Adi's MacBook and he uses it every day** (version 1 since 25 September 2026, version 2 since 11 October). Confirmed by use: opening things, the notch and its look, settings, the timer, flip (with and without an HDMI screen), music on Spotify, jobs, the character (and his head in the menu bar). Not yet confirmed one by one: hold-to-talk, Ask (Ollama or Anthropic), Notes/Reminders/diary, living bookmarks, the Focus filter, Apple Music, the first-run setup, picture upload for the character, script commands, `flip 90`/`flip 270`, Sparkle updates. `BLIND_SPOTS.md` sections B and E list the runtime guesses behind those.

Also tested: the JavaScript reference implementation of the brain (`reference-js/`) and the Swift port, 116 JavaScript + 159 Swift = 275 automated tests, and the phone prototype built on it.

## What to do, in order

1. Read `DAY_ONE.md` and follow it with Adi. It goes from a fresh Mac to a running app.
2. `swift test` at the repo root. It passes on the cloud Mac; if it fails here, see "How the tests work" below before touching any test or fixture.
3. `cd App && xcodegen generate`, then build the `Consigliere` scheme. It builds on the cloud Mac.
4. Run it. Walk through the smoke test at the end of `DAY_ONE.md`. For each thing that misbehaves, look in `BLIND_SPOTS.md` first: the likely cause is probably already written down.
5. When something in `docs/GUIDE.md` turns out to be wrong, fix the guide too, and update its Status lines. The guide is Adi's manual and it must stay true.

## Rules of the product. Do not break these while fixing things.

1. **The action happens first.** The line, the sound and the voice come after and never delay it.
2. **Fast.** Under 1.5 seconds from Enter to the thing being open. Measure it; treat a regression as a bug.
3. **Nothing to memorise.** The box matches *names*. There is no command language. Anything that is not "open a thing" is a gesture, a hotkey, or a tool that is itself just a name (`timer 10`, `note buy strings`).
4. **He never *speaks* first.** Voice and sound only answer something the person just did, or something they asked to be told (a timer ending). The character **never leaves the notch on his own** (Adi, 13 October 2026: "do not let him linger around ever"). Jobs no longer bring him out (`character.roam` defaults to off; a waiting job only shows his head, which since 6 December 2026 is a menu bar item, `MenuBarHead`, so it takes its own slot instead of covering other apps' icons the way the old wing beside the notch did). That head is the reminder Adi wants (24 October 2026: "i just wanted him in the notch, staring at me to indicate a task is due"). Since 14 December 2026 the head is always in the menu bar (Adi: "him make be there always, regardless of a job being active, and in the case a job isn't active, clicking him opens that add a job tab"): an active job makes him move in short bursts (about 4 seconds, about once a minute, because changing a menu bar picture constantly cost about 20% CPU in macOS's MenuBarAgent); with none he sits still. Active = not done and not skipped (started, put off and later-timed jobs count). Do not add conditions to it. `NotchController.ensureClosedShowing()` re-checks every 30 seconds, while a timer or music is beside the notch, that it is really on screen (and on every Space change), and the closed notch is rebuilt after sleep, wake and screen changes, because the notch library loses its window then without noticing. Do not make him fly out for jobs again. `pet` brings him out for at most 45 seconds, and home after 12 seconds untouched. The one other thing that shows unasked: once a day from `jobs.openListAt` (Adi's is 10:00; empty, so off, for new installs since configVersion 1) the jobs checklist opens by itself, silently, without taking the keyboard. (While Spotify plays music he started, a tiny cover and moving bars sit beside the closed notch, from design A that Adi chose on 9 December 2026; off with `music.showBesideNotch`.)
5. **One character, nothing more.** Adi reversed the old "no character" rule on 11 October 2026: a small sprite lives in the notch (his own art goes in `~/.consigliere/character/`, never in the repo). `pet` brings him out to be played with (petted, thrown, follow, fetch); he only talks right after something done to him, and goes home silently when left alone. Still no streaks, no dashboards, no watching the screen. He knows only the clock, the jobs Adi typed, and whether the Mac is being used (idle seconds, never content). (Text replacement in Brave, which followed keys typed there, and the tuner were deleted on 13 December 2026 to keep the app to what would impress someone trying it; `CatalogMigration.retiredTools` takes `tuner` out of old configs. `flip` left the default catalog the same day, and came back as a default on 14 December with `flip 90` and `flip 270` (Adi: "it'll be a fun thing, not just 180").) The tap shortcuts (10 November 2026, changed 6 December: double-tap Command opens the box (not Option, which the Claude app uses), double-tap Control saves the page, hold right Option talks; `TapDetector`, `KeyGestures`) watch modifier keys going down and up, and only the fact that some other key was pressed, never which. Another, Adi's of 9 December 2026: while the bars beside the notch show, `SpotifyBeat` taps Spotify's sound (a Core Audio process tap, Spotify only) and keeps just four loudness numbers so the bars follow the beat; nothing is stored. Jobs carried over are "owed", not a streak. One more exception, Adi's request of 15 November 2026: smart jobs send a new job's title, the names of his things and his folder names to the Ask provider (Ollama's cloud since 24 November 2026, Claude before; Anthropic can be chosen again since version 2.0.0), only when the plain rules cannot place the job, and only with his key (`Smart`, `AskClient.sortJobs`; off with `jobs.smart`). And, Adi's of 13 December 2026: with `gnani.on` and his key, the sound of a hold-to-talk (memory only, at most 30 seconds) and the names of his things go to Gnani's speech-to-text (api.vachana.ai) once, when the key comes up; Apple's words are used if it fails or takes longer than `gnani.timeoutSeconds` (`Gnani`, `GnaniClient`; off by default). And, Adi's of 11 December 2026 ("as long as it's not getting leaked and it's safe to open source"): while the lyrics view in the music player is showing, the playing song's title, artist, album and length go to LRCLIB (lrclib.net, no key, no cookies) to find its words, kept in `~/.consigliere/lyrics/` (`LyricsFinder`, `LyricsLogic`; off with `music.lyrics`).
6. **Version 2 is the current scope** (jobs with folders and smart jobs, character, diary, music with the Spotify player in the notch since 9 December 2026, which replaced the floating iPod of 6 December, and lyrics in it since 11 December: `docs/GUIDE.md` sections 20 to 23). New ideas go in the parked list at the end of `docs/GUIDE.md` until Adi asks for them. The tone for jobs is Sopranos: jobs, favours, what's owed.

## Map of the repo

| Path | What it is |
|---|---|
| `docs/GUIDE.md` | Adi's manual: every feature, every setting. Each section has an honest Status line. |
| `docs/ARCHITECTURE.md` | How the code fits together, file by file. Read this before changing the app. |
| `DAY_ONE.md` | Fresh Mac to running app, step by step. |
| `BLIND_SPOTS.md` | Every assumption that could not be checked without a Mac, and what to try if it is wrong. |
| `REFERENCES.md` | Third-party code and licences. |
| `reference-js/` | **The source of truth for behaviour.** Matcher, stash, lines, timer, bookmarks, reminders, asking, jobs. Plain JavaScript with tests. |
| `fixtures/` | Golden test data written by the JS tests. The Swift tests load these and must reproduce them. |
| `Sources/ConsigliereCore/`, `Tests/` | The brain ported to Swift. Foundation only, no UI. Must behave exactly like `reference-js/`. |
| `App/` | The Mac app. `project.yml` generates the Xcode project. `Consigliere/` is the source. `Vendor/DynamicNotchKit` is a lightly patched copy of the notch-window library. |
| `defaults/` | Shared data: the catalog of things to open and the 401 lines. |
| `scripts/` | Generators: Swift defaults from the shared JSON, the lines, the sounds, the dragon. |
| `prototype/` | The phone prototype (a single web page). Useful as a picture of how every screen should look and feel. |
| `docs/IPHONE.md` | Two iPhone Shortcuts that save to and pull from the same stash. Untested; not the priority. |
| `App/Consigliere/Character/` | The character: his frames, the window he roams in, and the job card beside him. |

## How the tests work. Read before "fixing" a failing test.

Behaviour is defined once, in JavaScript, and checked twice:

```
reference-js/*.js  --(node --test)-->  hand-written expectations pass  -->  writes fixtures/*.json
Sources/ConsigliereCore/*.swift  --(swift test)-->  must reproduce fixtures/*.json exactly
```

- If a Swift test fails, the Swift port is wrong (or will not compile). Fix the Swift. **Never edit a fixture by hand.**
- If the *behaviour* should change, change `reference-js/`, update its hand-written expectations, run `node --test reference-js/*.test.js` (this rewrites the fixtures), then bring the Swift into line.
- **What goes JS-first.** `reference-js/` stays the specification for everything it covers: the matcher, stash, lines and timer reading (`core.js`, `extras.js`), reminder and note parsing (`capture.js`), jobs (`jobs.js`), smart sorting (`smart.js`), config and catalog migration (`config.js`, `migrate.js`), music words (`music.js`), lyrics (`lyrics.js`), script commands (`scripts.js`), tap detection (`taps.js`) and jobs sync with Reminders, Calendar and Notes (`sync.js`). New behaviour that decides **what opens** or **what is planned** goes there first.
- **What is Swift only.** Platform glue that decides neither, tested in Swift directly with no fixture: Gnani (a file format and a web API, `GnaniTests`), the tool registry (`ToolsTests`), and when to look at the jobs again (`JobsSchedule`, checked against `shouldOpenList` in `JobsScheduleTests`). Code that only talks to macOS stays in `App/` and is checked by hand.
- `Sources/ConsigliereCore/DefaultCatalog.swift` is generated. Edit `defaults/catalog.json` and run `python3 scripts/gen_default_catalog.py`.
- After editing `defaults/lines.json` (or `scripts/build_lines.py`), run `python3 scripts/sync_app_resources.py` so the app bundles the new lines.
- The bundled dragon is drawn by `scripts/make_sprites.py`. Rerun it after changing him.

## Conventions

- Comments explain *why*, in plain words, because the owner of this code is learning. Keep that up.
- The app target is deliberately thin. Logic belongs in `ConsigliereCore`, where it can be tested without a Mac's UI.
- `Brain.swift` is the coordinator: since 14 December 2026 the work lives in `Features/` (timer, capture, jobs, music, character, ask), each owning its own state, and built-in tools are small structs in `Tools/` found through `Toolbox.registry`. To add a tool: a struct conforming to `Tool`, one line in the registry, and an entry in `defaults/catalog.json`. People's own commands are scripts in `~/.consigliere/commands/` (`docs/COMMANDS.md`). Views never do work; they read `NotchModel` and call the closures on it.
- For agents working in this repo (Adi, 14 December 2026): never run Python through a stdin heredoc (`python3 - <<'EOF'`); it triggers a permission prompt every time. Edit files with the Edit tool. For a script, save it to a file first (in the scratchpad, not the repo), then run that file.
- Secrets live in the Keychain (`AskClient.Keychain`), several items under the service `io.github.adisharma200606-star.consigliere`: the Ask keys (`ollama-api-key`, `anthropic-api-key`; Ask and smart jobs are bring-your-own-key, nothing is hosted), the Gnani key, the Spotify client ID, secret and refresh token, and passwords that script commands ask for. Never write them to a file or a log.
