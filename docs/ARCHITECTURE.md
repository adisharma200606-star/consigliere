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
                                        ├──▶ Opener          opens it (web pages in the chosen browser, apps, folders)   ← always first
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
| `JobSync.swift` | Jobs in Reminders, a calendar and Notes, decided without touching any of them. `reminders` is one round both ways: given today's jobs and the list's reminders as plain values, it returns the new day and the operations to do (create, update, delete). Each job keeps `reminderSeen`, what its reminder said when the two last agreed, so a difference tells which side changed (like a three-way merge). A failed fetch changes nothing; a whole list vanishing deletes nothing; a reminder already made is matched by title, never made twice. `calendar` is the one-way event plan, `notesPage` the day's note. `confirm` notes each operation once the app has done it. Port of `reference-js/sync.js`. |
| `JobsSchedule.swift` | "When should the app look at the jobs again?" `Jobs.nextCheck`: the next 04:00, the list's opening time, every 30 seconds while the list is due or he may fly out, and never more than 5 minutes. Swift only, tested in `JobsScheduleTests` against `shouldOpenList`: it times the asking and decides nothing. |
| `Gnani.swift` | Talking through Gnani: the 16 kHz WAV, the form fields and key terms, reading every shape of answer, and `choose` (Gnani's words if it heard any, else Apple's). Swift only, tested in `GnaniTests`; it is a file format and a web API, not brain behaviour, so it has no JavaScript twin. |
| `Smart.swift` | Smart jobs without the internet: which new jobs need the model's help, the words sent (the JSON shape asked for in words, since Ollama's cloud takes no schema), the request body, and checking the reply (read loosely, out of a fence or a sentence) so only real names come through. Port of `reference-js/smart.js`. The call itself is `AskClient.sortJobs`. |
| `Ask.swift` | What is sent with a question, when the clipboard is included, and splitting the reply into text and a command. |
| `AskProvider.swift` | Who answers Ask and smart jobs: Ollama or Anthropic. The address, how the key is sent, the Keychain slot, the default model, and Anthropic's list prices for the budget count. |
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
| `ConsigliereApp.swift` | Entry point. No main window. `AppDelegate` runs `IdentityMigration`, asks `FirstRunWindow.isNewInstall()` (before the config file exists), then creates the `Brain`. |
| `IdentityMigration.swift` | `AppIdentity`, the name macOS knows the app by (`io.github.adisharma200606-star.consigliere`, `com.adi.brochacho` until 14 December 2026), and a once-only copy of the old name's Keychain items and small settings to the new one. The old ones are left in place. Permissions cannot be copied; macOS asks for them again once. |
| `FirstRunWindow.swift` | The setup shown once on a genuinely new install: "Before we start." (browser, language for talking, the tap shortcuts), then "What he needs." (`PermissionsPage.swift`), then "Teach him a name." (add one web page of your own), then the tutorial slides. Saves through `Brain.update`, like Settings. |
| `PermissionsPage.swift` | "What he needs.": each permission with one line saying why and its own allow button, so macOS only prompts when asked to. Shown in the setup, or alone once on a Mac that already had Consigliere if something is missing. Nothing is asked at launch. |
| `Updater.swift` | Sparkle, for copies downloaded from GitHub Releases: a daily check of `appcast.xml` and **Check for Updates…** in the menu. Stays off until a real `SUPublicEDKey` is in `project.yml` (`docs/RELEASING.md`). |
| `Brain.swift` | **Start here.** The router: creates every feature, wires hotkeys, gestures and the notch's buttons to them, runs the box (`openBox`, `textChanged`, `submit`, `run`) and hold-to-talk, and owns the right-click menu. `run` opens sites, apps and folders itself (rule 1), hands tools to the `ToolRegistry`, and questions to `AskFeature`. |
| `Brain+Startup.swift` | Loading `config.json` at launch: the catalog migration and the one-time switch-off of flying out. |
| `Stage.swift` | What every feature shares: `NotchModel`, `NotchController`, `SoundPlayer`, `Mouth`, the current settings, usage counts, and the lines (`showLine`, `speak`, `refuse` for the "nope" sound with a reason). Closing the notch (`close`, `closeAfter`), with `onClose` hooks so each feature can drop what was pending, and the "which one?" chooser (`choose`). |
| `Features/TimerFeature.swift` | The one timer: the Clock app's when its shortcut exists, else its own countdown beside the notch; the face for picking a length, pause, more time. Tells the jobs when a job's timer ends (`onJobTimeUp`). |
| `Features/CaptureFeature.swift` | The stash (click, drop, save the page), living bookmarks, notes, reminders and the glance that lists them. |
| `Features/JobsFeature.swift`, `JobsFeature+Nudges.swift` | Today's jobs: the checklist, `jobs …`, `done …`, starting a job (starter first, then its timer), folders, smart jobs. `scheduleCheck` sets one timer for the next moment that matters (`Jobs.nextCheck`), redone after a wake, a clock change or a settings change. The second file: the check itself (the once-a-day list, whether he flies out), his card and menu while out, `quiet`, bedtime, and the diary note. |
| `Features/JobsSyncFeature.swift` | Owned by `JobsFeature`. About a second after every jobs save (and whenever EventKit announces a change, from this Mac or through iCloud), one round: fetch the Reminders list, ask `JobSync.reminders`, carry out the operations with EventKit, `confirm` each, then the same for the chosen calendar, then rewrite the day's note through `CaptureWriter.writeJobsNote`. Hands a changed day back with `write`, which saves and redraws silently. Asks for Reminders and Calendar access the first time each is switched on. Our own writes come back as one more announcement that finds nothing to do; six writing rounds in a row pause it (`BLIND_SPOTS.md` G1). |
| `Features/CharacterFeature.swift` | The dragon: owns `Roamer`, `JobCard` and `MenuBarHead`. `pet`, `go home`, what he says when petted or thrown, his head in the menu bar and `notch.log`. Never decides anything about jobs; `JobsFeature` tells it what to do and hears back through closures. |
| `Features/MusicFeature.swift` | `play …`, pause, next, volume, opening the player (or its wheel look), and the cover and bars beside the closed notch. |
| `Features/AskFeature.swift` | Asking the chosen provider (Ollama or Anthropic), and the copy button under an answer. |
| `Tools/Tool.swift` | The `Tool` protocol (`name`, `subtitle(searching:)`, `run(_:)`) and `Toolbox.registry`, the one list of built-in tools. **To add a tool:** write a small struct that conforms to `Tool`, add one line to that list, and add its entry to `defaults/catalog.json`. Brain does not change. |
| `Tools/*Tools.swift` | One small struct per tool, grouped by feature (`AppTools`: timer, flip, help, settings; `CaptureTools`, `JobsTools`, `MusicTools`, `CharacterTools`). Each knows its grey subtitle and calls its feature. |
| `Tools/ScriptTool.swift` | Runs his own commands: the path check, then `ScriptRunner`, then a line, the chooser, or a short reason why not. |
| `Commands/ScriptRunner.swift` | Starts a command with `Process` off the main thread: no shell, words as separate arguments, 5 seconds then stopped, at most 256 KB read. |
| `Commands/CommandLibrary.swift` | Finds command folders with a `manifest.json` at launch, and keeps their preferences (text in `command-preferences.json`, passwords in the Keychain). Exposes `fields`, `set(_:folder:key:)`, `problems` and `reload()` for a settings page. |
| `Menus.swift` | `MenuAction` (a menu item that runs a closure), the menu bar gear, and the menu it rebuilds each time it opens. |
| `DebugHooks.swift` | Debug builds only (`#if DEBUG`): `-openMusic`, `-musicSnapshot`, `-settingsSnapshot` launch arguments that save pictures of the notch or the settings to check a build. The Release copy in /Applications never has them. |
| `NotchModel.swift` | Everything the notch shows, as published properties, plus the closures the views call. |
| `NotchController.swift` | Wraps DynamicNotchKit. Adds what a launcher needs: the keyboard from the first moment, Escape, arrow keys, click-away. Also keeps the timer or music beside the closed notch on screen: rebuilt after sleep, wake and screen changes, and `ensureClosedShowing` on every Space change and every 30 seconds while one of them shows. |
| `NotchSensor.swift` | An invisible window over the physical notch that is always there, because DynamicNotchKit removes its own window when closed. Click = pull, right-click = menu, drop = save. |
| `Views/` | One file per screen: `InputScreen`, `LineScreen` (also `PullScreen`, `ChooserScreen`), `AnswerScreen`, `TimerScreen`, `GlanceScreen`, and `NotchRootView`, which switches between them and holds the small timer shown beside the closed notch. |
| `Theme.swift` | The Nocturne look: config values turned into the accent, ink colours, Helvetica and mono fonts, the spring, the grain texture; registers the bundled fonts at launch. |
| `HotkeyCenter.swift` | "ctrl+opt+space" from the config into a registered hotkey, with key-down and key-up. Also the tap shortcuts (`KeyGestures`) and `AccessibilityPermission`, which opens the System Settings page they need. |
| `Opener.swift` | Carries out an `ActionPlan`. Web pages go to the browser in `config.browser`, asked for by bundle identifier; empty (the default for new installs) means the Mac's default browser. If that is Brave, it launches Brave's program file directly so the profile flag survives. |
| `TabGrabber.swift` | Asks the front browser for its page, by AppleScript. |
| `Mouth.swift` | The voice: an Italian system voice reading English, or a recorded clip if one exists for the line. |
| `SoundPlayer.swift` | Plays the seven sounds and the trackpad taps. |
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
| `CaptureWriter.swift` | Makes the note (AppleScript, keeping its id) or the reminder (EventKit); reads upcoming reminders and ticks them off; reopens a note by id; appends to the day's diary note; rewrites the day's jobs note (`writeJobsNote`, for jobs sync). |
| `ScreenRotator.swift` | `flip` (180°), `flip 90` and `flip 270`: picks the screen (laptop when the lid is open, else main), asks `RotationBridge` to rotate it one way at a time, checks with `CGDisplayRotation` that it really turned before trying the next way, handles mirroring, and writes `~/.consigliere/flip.log`. |
| `AppIndex.swift` | Finds installed apps so any of them opens by name. |
| `TutorialWindow.swift` | The three slides. |
| `AskClient.swift` | HTTPS calls to the provider chosen in Settings → Ask (`AskProvider` in Core): Ollama's cloud or Anthropic, both at `/v1/messages`, the same request format. Bring your own key. `ask` for Ask, `sortJobs` for smart jobs, both through one `send` that checks the key and the budget first and counts the cost after. Also `AskClient.Keychain`, which every secret in the app goes through. Monthly spending ledger, shared by both. |
| `Character/CharacterSprite.swift` | The character's frames (from `~/.consigliere/character/`, else the bundled dragon) and the animated view. Pixel art is drawn without smoothing; pictures of 128 pixels or more (uploads) are smoothed. |
| `Character/CharacterMaker.swift` | Turns one uploaded picture into a character folder in `~/.consigliere/characters/`: cuts out the background (Vision on macOS 14+, a plain-colour flood fill on 13), trims, fits, and draws one frame per pose from `CharacterRecipe` (Core). Runs off the main thread. |
| `Character/Roamer.swift` | The small window he flies around the screen in. The window *is* him, so every other click goes through. Paths per boldness level, flying out from and back into the notch. |
| `Character/JobCard.swift` | The card beside him when he is clicked: the job, a line, two or three buttons. |
| `Character/MenuBarHead.swift` | His head as a real menu bar item, always there: still when no job is active, short bursts of animation about once a minute when one is (constant image changes cost about 20% CPU in macOS's MenuBarAgent). Click for the jobs list and its "add a job" field. A menu bar item gets its own slot, so it never covers other apps' icons. |
| `FocusFilter.swift` | A Focus filter (AppIntents) that keeps him in the notch during the Focus modes you pick. |
| `MusicPlayer.swift` | "play beabadoobee": Spotify's search (with your own Spotify developer key) or Apple Music's library, then AppleScript to play. Pause, next, volume. |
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
4. Enter calls `Brain.submit`. `ActionPlan.make` turns the decision into `.openURL(youtube, profile: personal)` (the profile only matters in Brave).
5. `Brain.run` calls **`Opener.run` first**. The browser gets the address.
6. Then `Stage.count` bumps the usage counter, and `Stage.showLine` picks a line (`Lines.pick`), shows it, maybe says it (`Mouth`), and schedules the notch to close.

`timer 10` goes the same way until step 5: the plan is `.openTool(tool: "timer", argument: "10")`, so `Brain.run` looks up "timer" in the `ToolRegistry` and calls `TimerTool.run`, which hands the words to `TimerFeature`. A script command's target is `script:<file>`, which the registry sends to `ScriptTool` by its prefix.

Every other feature follows the same pattern: a trigger, a decision from the brain, the action, then the line.

## What happens when a job is due

1. `JobsFeature.check` runs when `Jobs.nextCheck` says something may have changed (every 30 seconds while he may fly out, which is off by default) and asks `Jobs.nextNudge` (pure, tested) whether he should come out. It knows only the clock, `jobs.json`, the settings, whether a Focus filter or `quiet` is holding him in, and how many seconds since the last key press or mouse move.
2. If so, `CharacterFeature.flyOut` sends him out of the notch (`Roamer`) at the right boldness. No sound, no voice.
3. A click opens `JobCard`. **start it** runs the job's starter through `Opener` first (rule 1), starts the timer for the job's length (`TimerFeature.begin`), then says a line. He flies home.
4. If nobody clicks him, `Roamer` gives up after `jobs.roamMinutes`, and `JobDay.ignored` makes the next visit one level bolder.

## Timers and events

A timer that repeats wakes the Mac's processor each time, even when there is nothing to do. Until December 2026 several ran all day. Now the app waits for macOS to announce a change wherever it can, and the timers that remain run only while what they serve is there. Each one, and why it stays:

| Timer | When it runs | Why it is still a timer |
|---|---|---|
| `JobsFeature.checkTimer` | One at a time, set for the next moment that matters (`Jobs.nextCheck`): 04:00, `jobs.openListAt`, then every 30 s only until the list has opened; otherwise every 5 min | The list opens only once he has touched the Mac in the last two minutes, and macOS does not announce that. The 5 minutes are a safety net for clock changes macOS does not announce either (summer time). A wake, a clock change, a time zone change and a settings change each work it out again at once. With `character.roam` on it is every 30 s all day, as before, because flying out depends on idle time all day. |
| `NotchController.closedWatch` | Every 30 s, only while a timer or music is beside the closed notch | `ensureClosedShowing`. Sleep, wake, screen and Space changes are watched as events, but the notch library has lost its window in ways nothing announced. This net is what fixed his head vanishing in November; it has nothing to look for while nothing is beside the notch. |
| `TimerFeature.ticker` | Every 0.5 s, only while his own countdown runs (stops on pause, stop and the end) | The time beside the notch changes every second, and the end must be noticed. |
| `JobsSyncFeature.debounce` | Once, 1 s after a jobs change or an EventKit announcement, only with a sync switched on | Gathers a burst of changes into one round. It never repeats by itself: Reminders and Calendar announce their changes (`EKEventStoreChanged`). |
| `MenuBarHead` | Once a minute plus a 4-second burst, only while a job is active | His animation, by design (Adi, 14 December 2026). Nothing runs while no job is active. |
| `Roamer.ticker` | 30 times a second, only while he is out of the notch | He is moving. Stops the moment he is home. |
| `PlayingBars`, the music and wheel screens (`TimelineView`) | Only while they are on screen | Moving pictures. SwiftUI stops them when the view goes. |
| `SpotifyLibrary.timer` | Every 15 min (a minute either way) | Spotify does not announce library changes. Does nothing unless logged in. |
| `KeyGestures.permissionWatch` | Every 2 s, only until Accessibility is allowed | macOS does not announce the permission being granted, and the listeners must be set up again the moment it is. |
| The Accessibility light in Settings and on the permissions page | Every 2 s, only while that window is open and the answer is still no | Same reason. Until December 2026 it ran for as long as the window had ever been opened, closed or not, yes or no. |

Replaced by events in December 2026:

- **The 30-second jobs check** (all day, every day) became the single timer above. It also ran `ensureClosedShowing` all day; that moved to `closedWatch`.
- **Keeping Spotify hidden** (`SpotifyLocal.keepHidden`) asked Spotify every 0.25 s for 20 s after starting it. Now macOS reports each change to its hidden, active and finished-launching state (key-value observing), for the same 20 s.
- **His head after `pet`** came back at the next jobs check, up to 30 s after he was home. Now `Roamer.onOutChanged` hides it the moment he leaves and puts it back the moment he lands.

Wake-ups per minute with the Mac on and nobody at it (notch closed, no timer, no music, the list already opened today), counted from the code:

| | Before | After |
|---|---|---|
| Jobs check | 2 | 0.2 |
| Settings window opened once since launch, then closed | up to 30 | 0 |
| Spotify library | 0.07 | 0.07 |
| **Total** | **about 2 (up to 32 once Settings had been opened)** | **about 0.3** |
| His head, while a job is active (unchanged, by design) | about 8 | about 8 |

## Threads

Everything in the app runs on the main thread (`@MainActor`) except the network calls (`AskClient` and the music code use async/await) and his own commands (`ScriptRunner`, on a background queue). Speech recognition calls back on its own thread and hops to the main thread at once.


## Files it reads and writes

See "Where your files live" in `docs/GUIDE.md`. No secret is ever in those files. The secrets are several Keychain items, all under the service `io.github.adisharma200606-star.consigliere` and all through `AskClient.Keychain`: `ollama-api-key` and `anthropic-api-key` (Ask and smart jobs), `gnani-api-key`, `spotify-client-id`, `spotify-client-secret`, `spotify-refresh-token`, and one item per password a script command asks for (`CommandManifest.keychainAccount`).
