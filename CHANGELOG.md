# Changelog

What changed, newest first, in the style of [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). **2.0.0** is the first tagged release, the first that can be downloaded from GitHub's Releases page. Everything before it was installed straight from `main` with `scripts/install.sh`, so it is grouped by date. Within that history, **version 1** is everything from 25 September 2026, when the app first ran on a Mac, and **version 2** everything from 11 October 2026. The reasons behind many of these changes, with dates and quotes, are in [`docs/DECISIONS.md`](docs/DECISIONS.md).

## [2.0.2] - 2026-12-15

Hinglish, and languages from a list.

### Added
- **Hinglish.** "bhai spotify open karde", "spotify khol do" and "yaar youtube chala de" open the thing instead of going to Ask. Polite and Hindi words around a name (bhai, yaar, khol, chala, karde…) are dropped when what is left is exactly a name; searches and questions are read as before.
- **Who heard you.** With Gnani on, the box says *heard by gnani* or *heard by apple* after you talk.

### Changed
- **Languages from a list.** Gnani's Language and Apple's Language for talking are dropdowns of the languages each one hears, by name, instead of codes to type. Choosing saves it, and "✓ Saved" shows beside it.

## [2.0.1] - 2026-12-15

Fixes from the first day of 2.0.0 in use.

### Changed
- **Connecting Spotify, step by step.** Settings → Music opens with a *Connect Spotify* card: why a key of your own is needed (Spotify's rules since February 2026), a button to Spotify's Dashboard, what to type in each box with Copy buttons, a field for the Client ID that checks it looks right, and Connect. Once connected it folds to one line. The player's *Log in to Spotify* opens the card when nothing is set up yet.
- **Talking starts only when meant.** Anything pressed while right Option is held (⌥⌘Space with right Option a beat early) cancels the listening and runs nothing. While the tap shortcuts are on, the typed Talk hotkey (⌃⌥Space) is off, so holding right Option is the one way to talk.

### Fixed
- **Moving his head in the menu bar** (⌘-drag) no longer opens the jobs list: the drag ends with the same mouse-up as a click, so every move counted as one.

### Removed
- **The gear in the menu bar.** His head is always in the menu bar and right-clicking it gives the same menu (Settings, Mute, Check for Updates, Quit), so there is one icon instead of two. `menuBarIcon` in an old `config.json` is ignored.

## [2.0.0] - 2026-12-15

The first release for people other than its author: neutral defaults, a first-run setup, releases that update themselves, and everything from 13 to 15 December 2026.

### Added
- **Jobs sync** (Settings → Jobs → Sync; every part off until switched on). **Reminders, both ways:** jobs live in a Reminders list (*Consigliere* by default); ticking, unticking, renaming, timing or deleting a reminder on the iPhone changes the job, and a new reminder due today becomes a job, read like a typed one. **A calendar, one way:** jobs with a time become events; any calendar the Mac can write to works, including Google calendars added in System Settings → Internet Accounts. **Notes, one way:** a note per day, *Jobs · Tuesday 15 December*, as a checklist. Everything goes through Apple's own apps on the Mac; iCloud carries it on. A failed look at Reminders never deletes a job, and a reminder already made is never made twice.
- `jobs.sync` in `config.json` (`reminders`, `remindersList`, `calendar`, `notes`), and in `jobs.json` each job's `reminderID`, `reminderSeen` and `eventID`, and the day's `jobsNoteID`. Older files load unchanged.
- Calendar usage strings in the app, and Reminders strings that mention the jobs list.
- **Permissions, explained first.** Nothing is asked at launch any more. The setup's "What he needs." page gives each permission one line saying what it is for, with its own **allow** button, so macOS's prompt only appears when asked for; a Mac that already had Consigliere sees that page once, alone, if something is still missing. Hold-to-talk asks the first time it is used if the page was skipped.
- **Releases.** Pushing a `v*` tag builds a disk image and a zip on GitHub's cloud Mac and publishes them with checksums. Downloaded copies check for updates once a day with Sparkle 2.10.1, and only install an update signed with the project's key; **Check for Updates…** is in the menu. Copies built with `install.sh` do not check by themselves. See `docs/RELEASING.md`.
- **First-run setup**, on a new install only: "Before we start" (which browser, which language for talking, the tap shortcuts), then "What he needs" (the permissions, explained), then "Teach him a name" (what already opens, and adding one web page of your own with a live line showing what to type). Then the three slides.
- **Anthropic in Ask.** Settings → Ask → **Provider**: Ollama or Anthropic, each with its own key in the Keychain. Ask and smart jobs are bring-your-own-key: both providers are paid, and questions go straight from the Mac to the one chosen. A monthly budget of 0 means no limit.
- **Any picture can be him.** Settings → Advanced → Character → **Upload a picture…**: a sticker, a drawing or a photo. The background is cut out on the Mac, and he bobs and wobbles. Uploads are kept in `~/.consigliere/characters/`.
- **Script commands.** A program of your own in `~/.consigliere/commands/` runs by name, and what it prints becomes his line or a list to pick from. Only that folder can run. See `docs/COMMANDS.md`.
- **`flip 90` and `flip 270`** lay the screen on its side.
- **A time picker** for when the jobs list opens by itself each day (Settings → Jobs).
- Hold-to-talk can use **Gnani's speech-to-text** (api.vachana.ai), which is better with Indian English and Hindi. Off by default; the key is kept in the Keychain. Apple's words are used if Gnani has no key, fails, or takes longer than `gnani.timeoutSeconds`.
- `LICENSE` (GPL-3.0), `CONTRIBUTING.md`, `PRIVACY.md`, `SECURITY.md`, this changelog, and `docs/DECISIONS.md`. The guide is now a plain user manual, and its history moved to `DECISIONS.md`.

### Changed
- **Neutral defaults for new installs:** web pages open in the Mac's default browser (Search and Brave are options), talking listens for the Mac's own language (Apple's recogniser and Gnani), smart jobs are off, the jobs list has no folders and never opens by itself. Each can be switched on in Settings.
- `config.json` has a **`configVersion`**. An existing config keeps the old defaults (Search, `en-IN`, the `work` and `general` folders, smart jobs on, the list at 10:00) for any key it never set, so nothing changes on a Mac already in use. See `docs/CONFIG_MIGRATION.md`.
- **A new identity.** The bundle ID and Keychain service are `io.github.adisharma200606-star.consigliere` instead of `com.adi.brochacho`. The first launch copies the old keys and small settings across and leaves the old ones in place; macOS asks for some permissions once more (the list is under "The new identity" in `docs/DECISIONS.md`).
- `flip` is a built-in again, for everyone, after one day out of the list.
- **His head is always in the menu bar.** While a job is active he moves in short bursts (about 4 seconds, about once a minute) instead of all the time, which used a lot of CPU. With no active job he sits still, and a click opens the list ready to add one. He hides the moment he leaves the notch for `pet` and comes back the moment he is home, instead of at the next 30-second check.
- **Spotify stays out of sight whoever starts it** (Consigliere, Spotify's own "open at login", or a relaunch after an update), and for a few seconds when a song starts while it is hidden. Typing `spotify` still opens it normally.
- **Fewer wake-ups at rest** (about 0.3 a minute instead of 2, or 32 once Settings had been opened). The jobs are looked at when something can change instead of every 30 seconds; the check that the timer beside the notch is on screen runs only while something is there; the Accessibility light stops once allowed or when its window closes; keeping Spotify hidden listens for it showing itself instead of asking four times a second. Every remaining timer is listed in "Timers and events" in `docs/ARCHITECTURE.md`.
- **The Xcode project left git.** XcodeGen makes it fresh in `install.sh`, CI and the release run, so Xcode's own edits can never block an update. Nothing commits it any more.
- **Stricter CI.** Every push and pull request runs every JavaScript test file, checks that the committed fixtures are exactly what the JavaScript writes, runs `swift test`, builds the app and runs the install script in build-only mode; any red step fails the run.
- **The Brain split up.** Each feature (timer, capture, jobs, music, character, ask) is its own object in `Features/`, sharing the notch, sounds and voice through a `Stage`. Built-in tools are small plug-ins in `Tools/`, found by name in a `ToolRegistry`, so adding one never touches the Brain's routing.

### Removed
- **A trimmed built-in catalog** for new installs: Steam, Duolingo, LinkedIn, Claude, WhatsApp, VS Code, the `ipod` entry, and a character-specific nickname for `pet` are gone. Installed apps still open by name.
- The guitar and ukulele tuner. `CatalogMigration.retiredTools` takes `tuner` out of old configs.
- Text replacement in Brave.

## 2026-12-11

### Added
- Lyrics in the Spotify player, from LRCLIB. Timed lyrics scroll and light up the line being sung; click a line to jump there. Each song is looked up once and kept in `~/.consigliere/lyrics/`. Off with `music.lyrics`.

## 2026-12-09

### Added
- A Spotify player in the notch (double-tap Shift, or `music`), with Recent, Playlists, Liked, Albums, Artists and Search. A click-wheel look as well (`ipod`). It replaces the floating iPod from two days before.
- A small cover and moving bars beside the closed notch while music plays. The bars follow the beat by listening to Spotify's sound only, keeping four loudness numbers and nothing else.
- A logo (the notch as a fedora) and app icon, and a demo film in the README.

### Changed
- A new Settings window: dark, pages down the side, rare settings folded away, and changes save themselves.
- The player opens on what is playing only, narrow, straight under the notch.
- Spotify is started hidden and kept out of sight, and `play …` no longer falls back to opening Spotify's search page.
- Double-tap Command works as soon as Accessibility is allowed, with no restart.

### Fixed
- Return never reached the box on some screens.
- Spotify's API refusing large pages, which stopped artists from opening.
- The cover and bars beside the notch covering the first menu bar icon.

## 2026-12-06 and 2026-12-07

### Added
- A floating iPod for Spotify (replaced on 9 December), logging in to your own Spotify account, and a smarter `play …` that looks in your own library first.
- Timers can run in the Mac's Clock app through two Shortcuts.

### Changed
- Double-tap Command opens the box, instead of Option, which the Claude app uses.
- His head moved from a black wing beside the notch to a real menu bar item, so it no longer covers other icons. The timer left the notch wing too.
- The Bluetooth headphone fix from 15 November is rebuilt, because the sound still turned muffled the moment the talk key was held.
- Tap shortcuts stay off until Accessibility is allowed, so ⌘C then ⌘V no longer looks like a double tap.

## 2026-11-24

### Changed
- Ask and smart jobs are answered by Ollama's cloud instead of Claude.
- Web pages open in the Search browser instead of Brave, and the save gesture reads Search's tab. Brave is still a setting.

## 2026-11-15

### Added
- Job folders, and smart jobs: when the plain rules cannot tell what a job opens or which folder it goes in, a model is asked (Claude Haiku at first).
- Settings one click away, from a gear in the open notch.

### Changed
- The jobs list scrolls after five jobs, so the add line stays in view.
- With Bluetooth headphones on, listening uses the MacBook's own microphone.

## 2026-11-10

### Added
- Tap shortcuts: double-tap Option opens the box, double-tap Control saves the page, hold right Option to talk.
- A timer face where you pick the length by clicking, with pause.

### Changed
- The tuner hears a real guitar, with a clearer screen.

### Fixed
- His head beside the notch shows exactly when there is an active job, and no longer vanishes after sleep or a screen change.

## 2026-11-04

### Added
- Text replacement in Brave, using the list in System Settings (removed in 2.0.0).

### Fixed
- His head beside the notch: a stray fly-out setting is switched off once, and every decision is logged to `notch.log`.
- Build errors in the `notch.log` code.

## 2026-10-24 to 2026-10-29

### Changed
- After some back and forth, the settled behaviour: he never flies out for jobs, and a waiting job shows his head beside the notch whatever the fly-out switch says.

## 2026-10-26

### Changed
- The app is renamed from Brochacho to Consigliere. Old folders move over by themselves.

## 2026-10-12 and 2026-10-13

### Added
- Jobs as a real checklist: add, tick, start and delete in the list, a pixel explosion on tick, and the list opens by itself once a day from 10:00.
- `pet`: he comes out to play. Rub for hearts, drag and throw him, click to hop, Follow me, Fetch, and a speech bubble.
- `go home` sends him back from anywhere.
- Animated GIF characters, and `scripts/hat.py`, which puts a pixel fedora on a character GIF.

### Changed
- He never leaves the notch on his own: jobs no longer bring him out (`character.roam` off by default), and play ends after 12 seconds untouched or 45 seconds in all.

## Version 2 - 2026-10-11

Version 2, not a tagged release.

### Added
- Jobs: the day's to-do list, where each job knows what to open.
- A character who lives in the notch.
- A diary in Apple Notes.
- Music by name on Spotify or Apple Music.

### Fixed
- Music: AppleScript runs on the main thread (it failed silently after a search), a song is played inside its artist or album, and a rejected key is reported instead of opening the search page. Every step is logged to `music.log`.

## 2026-10-09

### Fixed
- Flip checks that the screen really turned, and tries other ways when an HDMI screen is connected.

## 2026-09-26 and 2026-09-30

### Fixed
- Built-in commands added after the first launch never reached an existing `config.json`. `CatalogMigration` now adds each new one once and never re-adds one deleted on purpose.
- Enter goes through one reliable key path, so it works through iPhone Mirroring too and never fires twice.

## Version 1 - 2026-09-25

Version 1, not a tagged release: the first day on a real Mac. Everything below was written before that, without a Mac, and built on GitHub's cloud Mac.

## 2026-09-24

### Added
- The timer screen with stop and more time, a glance at notes and reminders, flipping the screen, every installed app opening by name, an app picker, a three-slide tutorial, and one-command updates (`scripts/install.sh`).
- The Nocturne look: thin Helvetica, monospaced labels, hairlines, one steel accent, a rim of light and grain on the notch.
- CI commits the generated Xcode project, so the app opens with no Homebrew or XcodeGen (stopped in 2.0.0: the project is no longer in git).

### Changed
- Screen rotation uses a small original Objective-C bridge, `RotationBridge`.

## 2026-09-18 to 2026-09-20

### Added
- The brain in JavaScript with tests and golden fixtures, the phone prototype, the Swift port of the brain, and CI on a cloud Mac.
- The matcher, the stash, living bookmarks, the timer, tools that take words, the tuner, notes and reminders, Ask, the interface sounds and the line bank.
- The Mac app: the notch, hotkeys, opening things, drag to save, the voice, sounds, hold-to-talk, settings.

[2.0.2]: https://github.com/adisharma200606-star/consigliere/releases/tag/v2.0.2
[2.0.1]: https://github.com/adisharma200606-star/consigliere/releases/tag/v2.0.1
[2.0.0]: https://github.com/adisharma200606-star/consigliere/releases/tag/v2.0.0
