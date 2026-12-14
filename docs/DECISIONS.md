# Decisions and history

Why Consigliere is the way it is: the dated decisions and changes of mind behind the features in [`GUIDE.md`](GUIDE.md). The guide says how things work now; this file says how they got there. Adi's words are quoted exactly as he wrote them. For a plain list of changes by date, see [`CHANGELOG.md`](../CHANGELOG.md).

Organised by feature, in the guide's order. Dates are 2026.

---

## The app as a whole

- **First run on a Mac: 25 September.** Version 1 has been in daily use since then; version 2 since 11 October. Before 25 September the app was written without a Mac, from a phone, with GitHub's cloud Mac as the only compiler.
- **The name.** The app was called Brochacho until 26 October, when it was renamed Consigliere. Its old folders (`~/.brochacho`) move over by themselves, and its Keychain entries stayed filed under the old name `com.adi.brochacho` on purpose, so saved keys kept working. On 14 December 2026 the bundle ID and Keychain service became `io.github.adisharma200606-star.consigliere` (neutral, for the open-source release); `IdentityMigration` copies the old Keychain items and settings across once, and leaves the old ones in place. Details below, under "The new identity".
- **No character, then one character.** Version 1's rules said "no face" as well as nothing that watches you. Adi reversed that on 11 October: one small sprite lives in the notch.
- **Cutting to what would impress (13 December).** The guitar and ukulele tuner and text replacement in Brave were taken out, to keep Consigliere to what would impress someone trying it for the first time. `flip` left the built-in list the same day (and came back the next day, see "Flipping the screen"). All of them are in git history; the last commit with the tuner and text replacement is `47fbb3d`.
- **Neutral defaults for strangers (14 December).** Until then the defaults were Adi's own: links opened in Search, the Mac listened for Indian English (`en-IN`), the jobs list had `work` and `general` folders and smart sorting, the list opened itself at 10:00, and the built-in catalog had Steam, Duolingo, LinkedIn, Claude, WhatsApp, VS Code, an `ipod` entry and a character-specific nickname for `pet`. New installs now start neutral (the Mac's default browser and language, no folders, smart jobs off, the list never opening by itself, a shorter catalog). `configVersion` pins the old values into any existing config that never set them, so his Mac behaves exactly as before. How it works: `docs/CONFIG_MIGRATION.md`.
- **Releases, and the Xcode project leaving git (14 December).** Until then the Xcode project was generated on GitHub's cloud Mac and committed back to `main`, so the app could be opened without XcodeGen. That commit-back kept colliding with Xcode's own edits and blocking updates, so the project is no longer in git: `install.sh`, CI and the release run each make it fresh with XcodeGen. The same day, releases became possible for other people: pushing a `v*` tag builds a zip and a disk image, and downloaded copies update themselves with Sparkle (`docs/RELEASING.md`). CI became strict at the same time: every JavaScript test file, a check that the committed fixtures match the JavaScript, `swift test`, a full build, and the install script in build-only mode, and any red step fails the run.
- **First-run setup (14 December).** A stranger's catalog is small on purpose, so "what on earth opens?" is the first question. A setup page (browser, language, the tap shortcuts) and "Teach him a name" (what already works, and adding one page of your own) answer it. They show only when `config.json` did not exist at launch, so no Mac already using Consigliere sees them.
- **Fewer wake-ups (14 December).** The app used to wake every 30 seconds all day to look at the jobs and check the timer beside the notch, and the settings window kept asking about Accessibility every 2 seconds once it had been opened. Now one timer waits for the next moment that matters (04:00, the list's opening time, every 30 seconds only while the list is waiting for him), the notch check runs only while something is beside the notch, and macOS announces the rest (wake, screens, Spaces, Spotify showing itself). About 2 wake-ups a minute at rest (32 once Settings had been opened) became about 0.3. Nothing he sees happens later than before. The list: "Timers and events" in `ARCHITECTURE.md`.

## The new identity (14 December 2026)

Until 14 December 2026 macOS knew the app as `com.adi.brochacho`, a name with someone's first name and the app's old name in it. It is now `io.github.adisharma200606-star.consigliere` (why that one: the comment at the top of `App/Consigliere/IdentityMigration.swift`). This only matters to a Mac that ran Consigliere before that date.

The first time the renamed app starts, it copies the saved keys (Ollama, Spotify, Gnani, any other) and its small settings (tutorial seen, last timer length, where his head sits, and so on) across from the old name, and leaves the old ones where they were. The `~/.consigliere` folder and `config.json` are not affected at all. What cannot be copied, because macOS ties it to the app's name, has to be allowed again, once:

- **Keychain:** macOS may ask "Consigliere wants to use your confidential information stored in com.adi.brochacho", once for each saved key. Click **Always Allow**. If you click Deny, it asks again at the next two starts; after that, paste the key again in Settings.
- **Accessibility** (the tap shortcuts): System Settings → Privacy & Security → Accessibility. The old Consigliere entry may still be listed; remove it with **−** and switch on the new one, or Settings → General → Shortcuts → **Allow…**.
- **Microphone** and **Speech Recognition** (hold-to-talk): asked the first time you talk.
- **Automation** (saving the page in front, Notes and the diary, Spotify and Music): asked the first time each app is used.
- **Reminders**: asked the first time you add one.
- **System Audio Recording** (the bars that move with Spotify): asked the first time music plays with the bars on.
- **The Focus filter**, if you had added one: add it again (`GUIDE.md` section 21).
- **His head in the menu bar**: if macOS shows him under "Allow in the menu bar" (System Settings → Menu Bar) as a new app, switch him on there.

## Opening things

- **Sites open in Search, not Brave (24 November).** Until then every site opened in the right Brave profile (`personal` or `work`), by launching Brave with `--profile-directory`. Adi moved to Search, his own open-source browser, and web pages followed: `yt cats`, `gmail`, and links pulled back from the notch. Search is asked for by its bundle identifier, because "Search" is a common word and an older copy (Search.app.old) sits in /Applications beside the real one. Brave is still one setting away.

## Talking

- **Bluetooth headphones (15 November, rebuilt 6 December).** Listening switched to the MacBook's own microphone when Bluetooth headphones are on, so music does not drop to call quality. It was rebuilt on 6 December after Adi still heard the sound go bad the moment he held the key.
- **Gnani (13 December).** Adi's choice: with `gnani.on` and his key, the sound of a hold-to-talk (memory only, at most 30 seconds) and the names of his things go to Gnani's speech-to-text (api.vachana.ai) once, when the key comes up. Apple's words are used if it fails or takes longer than `gnani.timeoutSeconds`. Off by default.

## The tuner (removed)

- Built in the first week (18 September): YIN pitch detection, 17 tunings, a steady display. Improved on 10 November to hear a real guitar, with a clearer screen. Taken out on 13 December with text replacement. `CatalogMigration.retiredTools` removes a leftover `tuner` command from old configs.

## The timer

- **Timer screen (round two, 24 to 25 September):** stop, +1 min and +5 min.
- **Picking a length by clicking (10 November),** with pause.
- **Timers move to the Clock app (6 December).** Consigliere used to draw its own countdown in a black wing beside the notch, which floated over the menu bar and covered other apps' icons. The Clock app already shows a running timer in the menu bar, with its own pause and cancel, and rings when it ends. Adi chose that, and was happy to lose the spoken line at the end. The start shortcut was confirmed on his Mac the same day. His Mac's Shortcuts showed no Cancel Timer action on 6 December, which is why `timer stop` can only point at the menu bar when the stop shortcut is missing.

## Flipping the screen

- **Built in round two (24 September)** on a private macOS framework. The first version, a hand-written Swift and Objective-C runtime hack, did not work on real hardware; it was replaced the same day by a small original Objective-C bridge, `RotationBridge`.
- **"Flip does nothing" (26 September).** The real cause was upstream: `config.json` had been written on first launch, before `flip` existed, so the command was simply not in the list. The fix was `CatalogMigration`.
- **HDMI (9 October).** Flip worked until an HDMI screen was plugged in, then silently did nothing. Each attempt is now checked against the screen's real rotation, and the next method is tried if it did not turn. Confirmed on Adi's Mac with an HDMI screen connected on 9 October.
- **Out of the built-in list (13 December).** "Flip is Adi's own: useful to him, too niche for everyone." New installs stopped getting it; his config kept it.
- **Back for everyone, at 90, 180 and 270 (14 December).** Adi: "it'll be a fun thing, not just 180". `flip` is a built-in again, with `flip 90` and `flip 270` to lay the screen on its side. The 90 and 270 turns are not yet tried on a Mac.

## Ask

- **Claude first.** Ask was built on Claude (Claude Haiku), confirmed working on Adi's Mac on 15 November.
- **Ollama's cloud (24 November).** Adi asked to switch, to stop paying per question and to learn something new. Nothing runs on the Mac: the Ollama app is not used, so it takes no memory. Ollama answers the same request format Claude's API did, at its `/v1/messages` address, so only the address, the key and the model changed. A config that still names a Claude model moves to the default by itself.
- **Live web search** was considered and parked: Ollama's cloud has a web search API, but it takes several seconds.
- **Bring your own key, Ollama or Anthropic (version 2.0.0, 15 December).** For an open-source release, nothing is hosted and nobody pays for anyone else: each person pastes their own key, and questions go straight from their Mac to the company they picked. Ollama's cloud API keys are paid, not free, so the docs no longer promise a free tier; they link each company's pricing page instead of quoting prices. Anthropic came back as a second provider (Settings → Ask → **Provider**), with its own Keychain slot (`anthropic-api-key`, the one Claude's key used before 24 November). A monthly budget of 0 now means no limit.

## The voice and the lines

- **Line bank.** 233 lines on 19 September, 243 by version 1, 393 in 54 categories by early December, 401 in 56 categories now.

## Sounds

- Eight generated sounds in version 1. The eighth, `lock` (a string locking in tune), went with the tuner on 13 December.

## The settings window

- **Redesigned 9 December:** dark, in the notch's colours, pages down the side, rare settings folded away, changes saving themselves. Before that there was a Save button.
- **The icon (9 December):** the notch as a fedora, with two eyes in its shadow (`assets/logo.svg`).
- **Installed apps by name, and the app picker:** round two, 24 to 25 September.

## Look and feel

- **Chosen 25 September.** Nocturne, liner notes, drawn from Adi's own desktop (the dark blue Deftones wallpaper with its beam of light), then stripped of anything cute. It was picked from three rendered directions, after an amber CRT look and then a softer "Aurora" were rejected as generic or too cute. The phone prototype still shows Aurora.

## Hotkeys and tap shortcuts

- **Tap shortcuts (10 November):** double-tap Option opens the box, double-tap Control saves the page, hold right Option to talk.
- **Command instead of Option (6 December):** the Claude app uses double-tap Option.
- **Taps wait for Accessibility (6 December).** Without the permission macOS hides the other keys, so ⌘C then ⌘V looked like a double tap and copy-paste kept opening the notch. Since then the taps stay off until it is allowed.
- **No restart needed (8 to 9 December).** macOS decides once, when a global listener is set up, whether it may hear other apps' keys. Set up before Accessibility was allowed, it stayed deaf, so the taps did nothing until Consigliere was restarted. Since 9 December the listeners restart themselves the moment the permission arrives.
- **Hotkeys set by pressing them.** They used to be typed as text like `ctrl+opt+s`, and one typo silently switched that hotkey off.
- **The gear icon.** Adi switched the gear icon in the menu bar off on 6 December; his head in the menu bar carries the same menu.

## The stash and Enter

- **Enter through one path (30 September).** Enter was routed through the same key monitor that handles Escape and the arrows, instead of SwiftUI's own submit, which may not fire through iPhone Mirroring. The old path was removed, so there is exactly one and no double fire.

## Jobs

- **Version 2 (11 October):** jobs with starters.
- **A real checklist (12 October):** add, tick, start and delete in the list, a pixel explosion on tick, and the list opening by itself once a day from 10:00. In daily use on Adi's Mac since 12 October.
- **Folders and smart jobs (15 November),** Adi's request: smart jobs send a new job's title, the names of his things and his folder names, only when the plain rules cannot place the job, and only with his key. Answered by Claude Haiku until 24 November, Ollama's cloud since. Ollama's cloud models cannot be held to an exact reply format the way Claude could, so the shape is asked for in words, and a reply wrapped in a sentence or a code fence is still read.
- **Scrolling after five jobs (15 November),** so a long day no longer pushes the add line off the notch.
- **Owed, not a streak.** Jobs carried over are "owed"; there are no streaks, by rule.

## The character

This one changed its mind the most. In order:

- **11 October.** Version 2: a character who flies out of the notch when a job is due.
- **12 October.** `pet`: he comes out to play. `go home` sends him back. `scripts/hat.py` puts a pixel mafia fedora on a character GIF.
- **13 October.** "do not let him linger around ever." He never leaves the notch on his own: jobs no longer bring him out (`character.roam` off by default), and play ends after 12 seconds untouched or 45 seconds in all. Adi found him coming out about jobs annoying.
- **13 October, the same day.** His head beside the closed notch while a job waits was taken away (nothing of him should show unless called), then brought back, because Adi liked it as the reminder.
- **24 October.** He was made to fly out for jobs again, because without it Adi forgot his jobs. Undone the same day: "i just wanted him in the notch, staring at me to indicate a task is due."
- **29 October.** His head shows beside the notch whenever a job is waiting, whatever the fly-out switch says. Before that, a stray fly-out setting could hide the head completely. A change that removed fly-out entirely was reverted the same day: Adi wanted everything else exactly as it was.
- **4 November.** The stray fly-out setting is switched off once, and every decision about the head is logged to `notch.log`. The head beside the notch confirmed working again.
- **10 November.** The rule, exactly as Adi put it: "if active jobs, keep [him] ON notch, else NO." Active means not done and not skipped. Before this, he could vanish after a sleep or a screen change and stay gone; the closed notch is now rebuilt after sleep, wake and screen changes, and checked every 30 seconds.
- **6 December.** The head moved from a black wing beside the notch, which floated over the menu bar and covered the icons under it (Adi keeps about 20 up there), to a real menu bar item with its own slot.
- **14 December.** "him make be there always, regardless of a job being active, and in the case a job isn't active, clicking him opens that add a job tab." The head is always in the menu bar. With an active job he moves in short bursts, about 4 seconds about once a minute, because changing a menu bar picture constantly cost about 20% CPU in macOS's MenuBarAgent. With none he sits still.

- **14 December.** Any picture can be him: **Upload a picture…** in Settings cuts out the background on the Mac (Vision), trims it and makes it bob and wobble, so nobody has to draw sprite frames.

**The art on Adi's Mac.** His own character folder holds his own character art, with a mafia fedora put on every frame by `scripts/hat.py`. Art that belongs to someone else stays in that folder and never goes into the repo; the repo ships only the original orange dragon drawn by `scripts/make_sprites.py`.

## Music

- **Music by name (11 October),** confirmed with Spotify on Adi's Mac the same day. Two bugs on the way: the AppleScript that tells Spotify to play ran on a background thread after the network call, where it fails silently; and Spotify's `play track` only opens the page when given an artist address, so a song is now played inside its artist or album.
- **Spotify started hidden (6 December).** A cold launch was why `play slipknot` timed out. It costs some memory; Adi chose that for speed.
- **Smarter `play` (6 December).** Before, `play slipknot on spotify` searched for those exact words and played someone else, after a long wait for Spotify to start.
- **Logging in to his own account (6 December).** Until then Consigliere used an anonymous app key, which can search but sees nothing of his: no playlists, no history.
- **The floating iPod (6 to 9 December).** A floating iPod for Spotify came first. It was too big, would not close, and its wheel did not work, and was replaced on 9 December by the player in the notch.
- **The player in the notch (9 December).** Tested on Adi's Mac with his account: his playlists, covers and songs showed, and a song pressed started playing in 0.02 s. Playing through the Spotify app was measured at about 0.3 seconds. Made narrow the same day.
- **Beside the notch (9 December):** a tiny cover and moving bars, design A, which Adi chose. The same day: "the waves don't even follow the beats." Spotify stopped giving out a song's beats and tempo in 2024, so the bars now listen to Spotify's sound through a Core Audio process tap and keep four loudness numbers, nothing else.
- **Lyrics (11 December).** "as long as it's not getting leaked and it's safe to open source." LRCLIB was chosen because it needs no account and no key; Spotify's own lyrics can only be reached with a browser login cookie, which breaks often and is against Spotify's rules.

## Text replacement in Brave (removed)

- Added 4 November, Adi's choice: it followed the keys typed while Brave was in front, keeping only the last 64 characters in memory, never saved or logged, and used the replacements from System Settings. Taken out on 13 December with the tuner: watching what was typed in Brave is hard to explain to people who did not choose it, and Search, the default browser, does macOS's own text replacement already.

## How the project's status was tracked

Before the app ran on a Mac, every guide section carried one of three status labels: "brain tested", "Swift written" (passes a syntax check, not yet compiled), and "Mac app builds" (compiles on GitHub's cloud Mac, never run). The first cloud build compiled everything and all 41 Swift tests passed (24 September); there were 36 JavaScript tests then. Round two (24 to 25 September) added the timer screen, the glance, installed apps by name, the app picker, flip, the tutorial and one-command updates, all built before they were tried on a Mac.
