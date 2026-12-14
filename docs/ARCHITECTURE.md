# How Consigliere fits together

Written so that someone (or a Claude session) who has never seen the code can find their way around in ten minutes.

## The shape of it

```
   you                                   the Mac app (App/Consigliere)                          the brain (ConsigliereCore)
 ────────                          ───────────────────────────────────────                  ──────────────────────────────
  hotkey  ───────▶ HotkeyCenter ─┐
  click / drop ──▶ NotchSensor ──┤
  typing ────────▶ InputScreen ──┼──▶  Brain  ──── "what did he mean?" ───────────────────▶  Matcher  ──▶ Decision
  voice ─────────▶ Ears ─────────┘      │   ◀─── "then do this" ──────────────────────────  ActionPlan
                                        │
                                        ├──▶ Opener          opens it (web pages in Search, apps, folders)   ← always first
                                        ├──▶ a tool          found in the ToolRegistry by the entry's target (Tools/)
                                        │                      └──▶ a feature: TimerFeature, CaptureFeature, JobsFeature,
                                        │                           MusicFeature, CharacterFeature, AskFeature (Features/)
                                        └──▶ Stage           what every feature shares:
                                               ├──▶ NotchModel ──▶ the screens inside the notch (Views/)
                                               ├──▶ NotchController ──▶ DynamicNotchKit (opens, closes, glow, spring)
                                               ├──▶ SoundPlayer     sounds and trackpad taps     ◀── Feedback.spec
                                               ├──▶ Mouth           the Italian voice            ◀── Lines.pick
                                               └──▶ the settings, usage counts and line history
```

Three ideas explain most of the design:

1. **The brain decides, the app does.** `ConsigliereCore` has no UI, no network, no clock and no randomness of its own; time and random numbers are handed in. That is what lets it be tested completely without a Mac, and checked against the JavaScript reference line by line.
2. **One class knows everything; nothing else does.** `Brain` is the only place that creates and wires all the parts. Views hold no logic, and the helper classes do one job each and know nothing about one another.
3. **Each feature owns its own state.** Until December 2026 Brain held every feature itself and was nearly 2,000 lines long. Now it is a router of about 400: it runs the box (typing and talking), turns Enter into a plan, and hands the work on. The timer's countdown lives in `TimerFeature`, today's jobs in `JobsFeature`, and so on. What they all need, the notch, the sounds, the voice and the lines, is the `Stage`, handed to each feature when it is made.

## The brain: `Sources/ConsigliereCore`

| File | What it answers |
|---|---|
| `TextTools.swift` | Small text helpers: normalising, edit distance, percent-encoding. |
| `Catalog.swift` | What one "thing he can open" looks like (`CatalogEntry`). |
| `Matcher.swift` | "He typed `yt berserk`. What did he mean?" Returns a `Decision`: open, search, ask, empty or nothing. |
| `ActionPlan.swift` | Turns a `Decision` into a plain instruction: open this URL in this profile, open this app, show this tool, ask this question. |
| `Stash.swift` | Saved things, and the rules for handing one back (never repeat, mix fresh and old, skipped things go to the back). |
| `Lines.swift` | Which line he says, never repeating the last five, and whether it is spoken this time. |
| `Extras.swift` | The timer (reading "1h30", counting down, adding time, words that mean stop), living bookmarks (which entry moves), and folding the iPhone's files into the stash. |
| `CaptureLog.swift` | The short list of notes and reminders made from the notch, for the glance; and `InstalledApps`, which turns the apps found on disk into things the box can open. |
| `CatalogMigration.swift` | Keeps an existing `config.json` in step with new built-in commands added in later updates — see the note below. |
| `Capture.swift` | Reading "call mom tomorrow at 5" into a title and a time. |
| `Jobs.swift` | The day's jobs: reading "read 30 min, duolingo by 10pm", which of his things starts each job, carrying unfinished jobs to the next day, and `Jobs.nextNudge`, which decides when the character comes out, about what, and how boldly. Port of `reference-js/jobs.js`. Also folders: `work: …` when typing, `Jobs.sections` for the list, `fillIn` for suggestions that may only fill what is empty. |
| `Gnani.swift` | Talking through Gnani: the 16 kHz WAV, the form fields and key terms, reading every shape of answer, and `choose` (Gnani's words if it heard any, else Apple's). Swift only, tested in `GnaniTests`; it is a file format and a web API, not brain behaviour, so it has no JavaScript twin. |
| `Smart.swift` | Smart jobs without the internet: which new jobs need the model's help, the words sent (the JSON shape asked for in words, since Ollama's cloud takes no schema), the request body, and checking the reply (read loosely, out of a fence or a sentence) so only real names come through. Port of `reference-js/smart.js`. The call itself is `AskClient.sortJobs`. |
| `Ask.swift` | What is sent with a question, when the clipboard is included, and splitting the reply into text and a command. |
| `Tools.swift` | `ToolCall` (a tool, the words typed with it, its entry) and `ToolRegistry`, which finds the tool for an entry's target: an exact name, or a prefix (`script:`). Swift only, tested in `ToolsTests`: it is how the app finds code, not behaviour the JavaScript defines. |
| `Scripts.swift` | His own commands (`docs/COMMANDS.md`): the words that become a program's arguments, reading what it printed (Alfred-style JSON rows, a line, nothing, an error), the limits, and `checkPath`, the one safety check that only files really inside `~/.consigliere/commands` run. A script entry is `"kind": "script"` on disk but a `.tool` with the target `script:<file>` in memory, so no `switch` over entry kinds had to change (see the comment at the top of the file). Port of `reference-js/scripts.js`. |
| `CommandManifest.swift` | A command folder's `manifest.json`: name, aliases, `takesWords`, `mode`, `run`, and preferences, which become `CONSIGLIERE_PREF_<KEY>` variables. Also `fields`, the rows a settings page can show. Port of the manifest half of `reference-js/scripts.js`. |
| `Feedback.swift` | Which sound and which trackpad tap go with each event. |
| `Config.swift` | Every setting, each with a default, so a partial or old config file always loads. |
| `Stores.swift` | Where files live, and reading and writing them safely (atomic writes; a broken file is never deleted). |
| `DefaultCatalog.swift` | **Generated** from `defaults/catalog.json`. Do not edit by hand. |

Each of these is a port of a file in `reference-js/`. The port is kept honest by `fixtures/*.json`: the JavaScript tests write them, and the Swift tests must reproduce them.

## The app: `App/Consigliere`

| File | Job |
|---|---|
| `ConsigliereApp.swift` | Entry point. No main window. `AppDelegate` creates the `Brain`. |
| `Brain.swift` | **Start here.** The router: creates every feature, wires hotkeys, gestures and the notch's buttons to them, runs the box (`openBox`, `textChanged`, `submit`, `run`) and hold-to-talk, and owns the right-click menu. `run` opens sites, apps and folders itself (rule 1), hands tools to the `ToolRegistry`, and questions to `AskFeature`. |
| `Brain+Startup.swift` | Loading `config.json` at launch: the catalog migration and the one-time switch-off of flying out. |
| `Stage.swift` | What every feature shares: `NotchModel`, `NotchController`, `SoundPlayer`, `Mouth`, the current settings, usage counts, and the lines (`showLine`, `speak`, `refuse` for the "nope" sound with a reason). Closing the notch (`close`, `closeAfter`), with `onClose` hooks so each feature can drop what was pending, and the "which one?" chooser (`choose`). |
| `Features/TimerFeature.swift` | The one timer: the Clock app's when its shortcut exists, else its own countdown beside the notch; the face for picking a length, pause, more time. Tells the jobs when a job's timer ends (`onJobTimeUp`). |
| `Features/CaptureFeature.swift` | The stash (click, drop, save the page), living bookmarks, notes, reminders and the glance that lists them. |
| `Features/JobsFeature.swift`, `JobsFeature+Nudges.swift` | Today's jobs: the checklist, `jobs …`, `done …`, starting a job (starter first, then its timer), folders, smart jobs. The second file: the check every 30 seconds (the once-a-day list, whether he flies out), his card and menu while out, `quiet`, bedtime, and the diary note. |
| `Features/CharacterFeature.swift` | The dragon: owns `Roamer`, `JobCard` and `MenuBarHead`. `pet`, `go home`, what he says when petted or thrown, his head in the menu bar and `notch.log`. Never decides anything about jobs; `JobsFeature` tells it what to do and hears back through closures. |
| `Features/MusicFeature.swift` | `play …`, pause, next, volume, opening the player (or its wheel look), and the cover and bars beside the closed notch. |
| `Features/AskFeature.swift` | Asking Ollama, and the copy button under an answer. |
| `Tools/Tool.swift` | The `Tool` protocol (`name`, `subtitle(searching:)`, `run(_:)`) and `Toolbox.registry`, the one list of built-in tools. **To add a tool:** write a small struct that conforms to `Tool`, add one line to that list, and add its entry to `defaults/catalog.json`. Brain does not change. |
| `Tools/*Tools.swift` | One small struct per tool, grouped by feature (`AppTools`: timer, flip, help, settings; `CaptureTools`, `JobsTools`, `MusicTools`, `CharacterTools`). Each knows its grey subtitle and calls its feature. |
| `Tools/ScriptTool.swift` | Runs his own commands: the path check, then `ScriptRunner`, then a line, the chooser, or a short reason why not. |
| `Commands/ScriptRunner.swift` | Starts a command with `Process` off the main thread: no shell, words as separate arguments, 5 seconds then stopped, at most 256 KB read. |
| `Commands/CommandLibrary.swift` | Finds command folders with a `manifest.json` at launch, and keeps their preferences (text in `command-preferences.json`, passwords in the Keychain). Exposes `fields`, `set(_:folder:key:)`, `problems` and `reload()` for a settings page. |
| `Menus.swift` | `MenuAction` (a menu item that runs a closure), the menu bar gear, and the menu it rebuilds each time it opens. |
| `DebugHooks.swift` | Debug builds only (`#if DEBUG`): `-openMusic`, `-musicSnapshot`, `-settingsSnapshot` launch arguments that save pictures of the notch or the settings to check a build. The Release copy in /Applications never has them. |
| `NotchModel.swift` | Everything the notch shows, as published properties, plus the closures the views call. |
| `NotchController.swift` | Wraps DynamicNotchKit. Adds what a launcher needs: the keyboard from the first moment, Escape, arrow keys, click-away. |
| `NotchSensor.swift` | An invisible window over the physical notch that is always there, because DynamicNotchKit removes its own window when closed. Click = pull, right-click = menu, drop = save. |
| `Views/` | One file per screen: `InputScreen`, `LineScreen` (also `PullScreen`, `ChooserScreen`), `AnswerScreen`, `TimerScreen`, `GlanceScreen`, and `NotchRootView`, which switches between them and holds the small timer shown beside the closed notch. |
| `Theme.swift` | The Nocturne look: config values turned into the accent, ink colours, Helvetica and mono fonts, the spring, the grain texture; registers the bundled fonts at launch. |
| `HotkeyCenter.swift` | "ctrl+opt+space" from the config into a registered hotkey, with key-down and key-up. Also the tap shortcuts (`KeyGestures`) and `AccessibilityPermission`, which opens the System Settings page they need. |
| `Opener.swift` | Carries out an `ActionPlan`. Web pages go to the browser in `config.browser` (Search), asked for by bundle identifier. If that is Brave, it launches Brave's program file directly so the profile flag survives. |
| `TabGrabber.swift` | Asks the front browser for its page, by AppleScript. |
| `Mouth.swift` | The voice: an Italian system voice reading English, or a recorded clip if one exists for the line. |
| `SoundPlayer.swift` | Plays the eight sounds and the trackpad taps. |
| `Ears.swift` | Hold-to-talk speech recognition. With Gnani on, also keeps the raw sound (`SoundTape`, memory only, 30 s at most) for `GnaniClient`. |
| `GnaniClient.swift` | Sends one held-to-talk clip to Gnani's speech-to-text and logs only timing and success to `~/.consigliere/gnani.log`. The key is in the Keychain (`gnani-api-key`). |
| `Microphone.swift` | `MicStream`: listens to one chosen microphone through `AVCaptureSession`, a fresh one per listen. Uses the default only when it is the Mac's own or a wired one; otherwise (Bluetooth, aggregate, virtual) the built-in microphone, so headphones never drop into muffled headset mode. Used by `Ears`. |
| `ClockTimer.swift` | Hands timers to the Mac's Clock app by running two shortcuts (`Consigliere Timer`, `Consigliere Timer Stop`) with `/usr/bin/shortcuts`. Brain falls back to its own countdown when they are missing or fail. |
| `Music/SpotifyAuth.swift` | Logs in to his Spotify account once (authorization code with PKCE; a tiny listener on 127.0.0.1:8973 catches the answer). Refresh token in the Keychain. |
| `Music/SpotifyWeb.swift` | Spotify's Web API as him: recently played, playlists, liked songs, artists, what is inside a playlist/album/artist, search, and play (Premium). Turns answers into `LibraryItem`s. |
| `Music/SpotifyLocal.swift` | The Spotify app on this Mac: starts it hidden, the buttons by AppleScript (with a 4 s limit), and Now Playing from Spotify's PlaybackStateChanged announcements plus covers. |
| `Music/SpotifyLibrary.swift` | His library cached in `~/.consigliere/spotify-library.json`, refreshed in the background. `SpotifyPlayer` is the one place deciding how to play something (app first for a song in its context, Web API for whole things and Liked Songs). |
| `Music/MusicDeck.swift`, `Views/MusicScreen.swift` | The music player in the notch (narrow since 9 Dec 2026): `page` is `.now` (cover, song, buttons, a six-item menu) or `.browse` (one list: Recent, Playlists, Liked, Albums, Artists, Search, going inside playlists, albums and artists). `MusicScreen.room` sizes everything to the notch window, which is half the screen tall. The model holds every click and key; the view only draws it. |
| `Music/LyricsFinder.swift` | Lyrics for the player (11 Dec 2026): asks LRCLIB (lrclib.net) with the song's title, artist, album and length, only while the lyrics view shows; exact lookup first, then a looser search on the cleaned title. Keeps every answer in `~/.consigliere/lyrics/` (a file per song, named by a hash of its Spotify address). The choosing and the reading of timed lines are `LyricsLogic` in ConsigliereCore (`reference-js/lyrics.js`). The view is `LyricsPanel` in `Views/MusicScreen.swift`. |
| `Music/WheelMenu.swift`, `Views/WheelScreen.swift` | The same player as a click-wheel player (design E): the menu stack, the wheel (drag, trackpad via `NotchController`'s scroll monitor, arrow keys) and its drawing. `NotchModel.screen == .wheel`. |
| `CaptureWriter.swift` | Makes the note (AppleScript, keeping its id) or the reminder (EventKit); reads upcoming reminders and ticks them off; reopens a note by id; appends to the day's diary note. |
| `ScreenRotator.swift` | `one eighty`: picks the screen (laptop when the lid is open, else main), asks `RotationBridge` to rotate it one way at a time, checks with `CGDisplayRotation` that it really turned before trying the next way, handles mirroring, and writes `~/.consigliere/flip.log`. |
| `AppIndex.swift` | Finds installed apps so any of them opens by name. |
| `TutorialWindow.swift` | The three slides. |
| `AskClient.swift` | HTTPS calls to Ollama's cloud, at its Claude-compatible `/v1/messages` (Claude itself until 24 Nov 2026): `ask` for Ask, `sortJobs` for smart jobs, both through one `send` that checks the key and the budget first and counts the cost after. Key in the Keychain (which also holds the Spotify keys). Monthly spending ledger, shared by both. |
| `Character/CharacterSprite.swift` | The character's frames (from `~/.consigliere/character/`, else the bundled dragon) and the animated view. |
| `Character/Roamer.swift` | The small window he flies around the screen in. The window *is* him, so every other click goes through. Paths per boldness level, flying out from and back into the notch. |
| `Character/JobCard.swift` | The card beside him when he is clicked: the job, a line, two or three buttons. |
| `Character/MenuBarHead.swift` | His head as a real menu bar item, always there: still when no job is active, short bursts of animation about once a minute when one is (constant image changes cost about 20% CPU in macOS's MenuBarAgent). Click for the jobs list and its "add a job" field. A menu bar item gets its own slot, so it never covers other apps' icons. |
| `FocusFilter.swift` | A Focus filter (AppIntents) that keeps him in the notch during the Focus modes Adi picks. |
| `MusicPlayer.swift` | "play beabadoobee": Spotify's search (with a free key) or Apple Music's library, then AppleScript to play. Pause, next, volume. |
| `SettingsWindow.swift` | The settings window: a dark sidebar of pages (General, Things, Music, Jobs, Voice and sound, Ask, Advanced) built from small `Card`, `Row` and `More` pieces. `SettingsState` saves every change through the Brain half a second after it is made. |
| `Resources/` | `lines.json` (copied from `defaults/` by `scripts/sync_app_resources.py`), `sounds/*.wav` (made by `scripts/make_sounds.py`), `fonts/` (IBM Plex Mono) and `textures/grain.png`. Xcode flattens all of these into the top of the app's Resources folder. |

## Why an existing config.json needs a migration

`config.json` is written once, the very first time Consigliere runs, with whichever built-in commands
existed in `DefaultCatalog.entries` at that moment. Every command added in a later update — `flip`,
`settings`, `help`, `bored`, and whatever comes after them — would otherwise never reach someone who
already has a config.json, no matter how many times they update: loading a config that already has a
`catalog` array just uses it as-is.

`CatalogMigration.merge`, run once at every launch (`Brain.init`, right after loading the config), fixes
this: it adds any built-in entry that is missing and has never been offered before, and remembers every
built-in it has ever offered in a small separate file, `catalog-migrations.json` — so if the person deletes
a built-in on purpose from Settings, it stays deleted forever rather than reappearing on the next update.
Nothing about a person's own entries is ever touched.

This is also the actual root cause found for "`180` does nothing": on Adi's Mac, `flip` (and `settings`,
`help`, `bored`) had simply never existed in his live catalog, because his config.json predated them.

## Why rotation is Objective-C, not Swift

Everything else in `App/Consigliere` is Swift. `App/RotationBridge` is a small, separate, all-Objective-C
Swift Package (like `App/Vendor/DynamicNotchKit`, but original code, not vendored). The reason: rotating the
screen means calling a private, undocumented macOS class (`MPDisplay`) that has no header anywhere. In
Objective-C, one line — a category that just *declares* the two method names exist — is enough to let the
compiler accept a completely ordinary `[[cls alloc] initWithCGSDisplayID:...]` call, which then runs
correctly at run time against whatever class `cls` actually is. Doing the equivalent from Swift means manually
resolving `alloc`/`init` through the Objective-C runtime with raw C function pointers — which a first attempt
at this got wrong, silently, with no compiler to catch it. See `RotationBridge.m` for the actual code and
`BLIND_SPOTS.md` D1 for the history.

## What happens when he types `yt` and presses Enter

1. The **open** hotkey fires. `HotkeyCenter` calls `Brain.toggleBox`, which calls `openBox`.
2. `openBox` resets `NotchModel` to the input screen and calls `NotchController.open(takeKeyboard: true)`. The controller asks DynamicNotchKit to expand and, without waiting for the animation, makes the new window take the keyboard. `SoundPlayer` plays *open*.
3. Each keystroke reaches `InputScreen`'s text field, which calls `model.onTextChange`, which is `Brain.textChanged`. That runs `Matcher.match` and publishes the rows.
4. Enter calls `Brain.submit`. `ActionPlan.make` turns the decision into `.openURL(youtube, profile: personal)`.
5. `Brain.run` calls **`Opener.run` first**. Search gets the address.
6. Then `Stage.count` bumps the usage counter, and `Stage.showLine` picks a line (`Lines.pick`), shows it, maybe says it (`Mouth`), and schedules the notch to close.

`timer 10` goes the same way until step 5: the plan is `.openTool(tool: "timer", argument: "10")`, so `Brain.run` looks up "timer" in the `ToolRegistry` and calls `TimerTool.run`, which hands the words to `TimerFeature`. A script command's target is `script:<file>`, which the registry sends to `ScriptTool` by its prefix.

Every other feature follows the same pattern: a trigger, a decision from the brain, the action, then the line.

## What happens when a job is due

1. Every 30 seconds `JobsFeature.check` asks `Jobs.nextNudge` (pure, tested) whether he should come out. It knows only the clock, `jobs.json`, the settings, whether a Focus filter or `quiet` is holding him in, and how many seconds since the last key press or mouse move.
2. If so, `CharacterFeature.flyOut` sends him out of the notch (`Roamer`) at the right boldness. No sound, no voice.
3. A click opens `JobCard`. **start it** runs the job's starter through `Opener` first (rule 1), starts the timer for the job's length (`TimerFeature.begin`), then says a line. He flies home.
4. If nobody clicks him, `Roamer` gives up after `jobs.roamMinutes`, and `JobDay.ignored` makes the next visit one level bolder.

## Threads

Everything in the app runs on the main thread (`@MainActor`) except the network calls (`AskClient` and the music code use async/await) and his own commands (`ScriptRunner`, on a background queue). Speech recognition calls back on its own thread and hops to the main thread at once.


## Files it reads and writes

See "Where your files live" in `docs/GUIDE.md`. The only secret, the API key, is in the Keychain.
