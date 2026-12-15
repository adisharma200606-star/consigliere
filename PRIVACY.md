# Privacy

Consigliere runs on your Mac. It has no server, no account and no analytics. Most of what it does never touches the internet.

This page lists every way it can send something off your Mac: what is sent, to whom, when, and how to switch it off. It was written by reading the code (every `URLSession` call in `App/Consigliere/`, and the Sparkle updater's settings). If the code and this page ever disagree, the page is wrong. Please report it (see `SECURITY.md`).

Ollama, Anthropic, Gnani and Spotify need a key or a login that you add yourself; without one, nothing goes to that service. LRCLIB needs no key, and is only asked while the lyrics view is showing. The daily update check (Sparkle) only runs by itself in downloaded copies. Commands you add yourself can use the network as they like.

## What can leave the Mac

### Ask: Ollama's cloud (ollama.com) or Anthropic (anthropic.com)

Ask is bring-your-own-key. You choose one provider in **Settings → Ask → Provider**, and only that one is ever sent anything. There is no server of this project's in between.

- **What:** the question you typed, plus a fixed set of instructions for the model, and the model's name and a few request settings (length, effort). If the question contains the word *this* or *these* (`explain this`), the text on your clipboard is added, cut to a maximum length. Otherwise the clipboard is not read at all.
- **When:** only when you press Enter on a row that says **Ask: …**.
- **To:** with **Ollama**, `https://ollama.com/v1/messages`, over HTTPS, with your Ollama API key. With **Anthropic**, `https://api.anthropic.com/v1/messages`, over HTTPS, with your Anthropic API key. The same content goes to either.
- **Off:** do not add a key for the chosen provider (Settings → Ask). Without a key, nothing is sent; the notch asks for one.
- The provider's own privacy policy covers what happens to the question after that. Both are paid services; you pay them directly.

Code: `AskClient.ask`, `Ask.build` and `Ask.wantsClipboard` in `Sources/ConsigliereCore/Ask.swift`, `AskProvider` in `Sources/ConsigliereCore/AskProvider.swift`, `AskFeature.ask`.

### Smart jobs: the Ask provider (Ollama or Anthropic)

- **What:** the title of each new job the plain rules could not place, the names of things that can be opened, and your job folder names. "Names of things" means the names of your catalog entries and, while **Every app on this Mac opens by name** is on, the names of the apps installed on your Mac, up to 400 names in total. No addresses, no notes, no clipboard.
- **Off by default.** Only when you have switched it on and added a key for the Ask provider.
- **When:** right after you add a job that the built-in rules cannot match to something to open, or to a folder. Jobs the rules already placed are never sent.
- **To:** the same provider, address and key as Ask.
- **Switch:** the smart-jobs switch in Settings → Jobs (`jobs.smart`). Configs from before 14 December 2026 had it on; check yours.

Code: `Smart` in `Sources/ConsigliereCore/Smart.swift`, `AskClient.sortJobs`, `JobsFeature.sortWithOllama`.

### Hold-to-talk with Gnani (api.vachana.ai)

- **What:** the sound recorded while you held the talk key, at most 30 seconds, as a WAV file. With it go the language (your Mac's own unless you set `gnani.language`), the model name, and up to 200 names of your things as hints (the same names as above, including installed apps, plus their nicknames).
- **When:** once per hold-to-talk, when you let go of the key, and only if Gnani is switched on and has a key. The sound is kept in memory only, and dropped at the next hold. It is never written to disk.
- **To:** `https://api.vachana.ai/stt/v3`, over HTTPS, with your Gnani key.
- **Off by default.** Switch: Settings → General → Talking → **Hear me with Gnani** (`gnani.on`).
- The log `~/.consigliere/gnani.log` records how long each request took and whether it worked. It never records the sound, the words or the key.

Code: `GnaniClient.swift`, `Sources/ConsigliereCore/Gnani.swift`, `Ears.swift`, `Brain.stopTalking`.

### Hold-to-talk with Apple's recogniser

Hold-to-talk always uses Apple's Speech framework, with Gnani or without it. The app asks for recognition on the Mac itself, but only gets it when the language it listens for supports that on your Mac. That language is your Mac's own unless you set another (`speechLocale`). **When it does not, macOS sends the audio to Apple to be recognised**, under Apple's privacy policy. The names of your things go along as hints. The app does not currently show which of the two is in use.

- **Off:** do not hold the talk key, or refuse the microphone and speech recognition permissions when macOS asks (System Settings → Privacy & Security). Nothing is recorded unless the key is held.

Code: `Ears.swift` (`requiresOnDeviceRecognition`, `contextualStrings`).

### Lyrics: LRCLIB (lrclib.net)

- **What:** the playing song's title, artist, album and length. Nothing about you. The connection keeps no cookies and no cache, and identifies itself only as "Consigliere (a macOS notch app)".
- **When:** only while the lyrics view in the music player is showing, and once per song. The answer, including "none found", is kept in `~/.consigliere/lyrics/`. "None found" is asked again after a week.
- **To:** `https://lrclib.net/api/get` and `/api/search`. No key, no account.
- **Off:** Settings → Music → **Lyrics in the player** (`music.lyrics: false`). The button disappears and nothing is ever sent.

Code: `App/Consigliere/Music/LyricsFinder.swift`.

### Spotify (accounts.spotify.com, api.spotify.com)

Only if you set Spotify up (a Client ID in Settings → Music, and a login).

- **Login:** a standard Spotify login (authorization code with PKCE) in your browser. No password passes through Consigliere. For up to three minutes during the login, the app listens on `http://127.0.0.1:8973/callback`, on this Mac only, to catch Spotify's answer. Spotify then gives a refresh token, which is kept in the Keychain.
- **Your library:** while you are logged in, the app reads your profile, recently played songs, playlists and their songs, liked songs, followed and top artists, and albums from Spotify's Web API. It does this at launch, every 15 minutes, and when the player opens if the copy is more than two minutes old. The copy is kept in `~/.consigliere/spotify-library.json`. Cover pictures are downloaded from the addresses Spotify gives.
- **Searches:** the words after `play …`, and what you type in the player's Search, go to Spotify's search, unless your own library already has the match.
- **Changes:** pressing ♥ adds or removes a song in your Liked Songs. Playback normally goes to the Spotify app on your Mac by AppleScript. The Web API is only used to play when that fails.
- **Without a login,** with a Client ID and secret, the app gets an anonymous token from Spotify and uses it only to search for what to play.
- **Off:** **Log out** in Settings → Music, which forgets the token and the saved library, or set **Music plays in** to Apple Music. Apple Music is controlled on the Mac only, by AppleScript, with nothing sent by Consigliere.

Code: `App/Consigliere/Music/SpotifyAuth.swift`, `SpotifyWeb.swift`, `SpotifyLibrary.swift`, `SpotifyLocal.swift`, `MusicPlayer.swift`.

### Checking for updates: Sparkle (github.com)

Only in a copy **downloaded from the Releases page**. (Every release since 2.0.0 carries the project's update signing key; a copy built without one keeps the updater switched off. See `docs/RELEASING.md`.)

- **What:** a plain request for one file, `appcast.xml`, which says what the newest version is. If you then choose to install an update, the new version's zip is downloaded from the same place. Nothing about you or your use is sent: Sparkle's optional "system profile" is not switched on. As with any download, GitHub sees your IP address and the app's name and version.
- **When:** once a day, and when you click **Check for Updates…** in the menu.
- **To:** `https://github.com/adisharma200606-star/consigliere/releases/latest/download/appcast.xml` (GitHub may redirect the download to its own file servers).
- **Never by itself in a copy built from source with `scripts/install.sh`:** the script switches the daily check off, because that copy is updated by running the script again. **Check for Updates…** still asks if you click it.
- **Off:** set `SUEnableAutomaticChecks` to `false` (in `App/project.yml` before building, or with `defaults write io.github.adisharma200606-star.consigliere SUEnableAutomaticChecks -bool false`).

Code: `App/Consigliere/Updater.swift`, `SUFeedURL` in `App/project.yml`.

### Your own commands (script commands)

A command in `~/.consigliere/commands/` (`docs/COMMANDS.md`) is a program **you** put there, and Consigliere runs it when you type its name. Consigliere itself sends nothing for it, but the program can do anything a program on your Mac can do, **including using the network** (a weather command, say, asks a weather service). What a command sends, and to whom, is up to the command. Only run commands you wrote or have read.

- **What the command receives:** the words you typed after its name, as separate arguments, and the preferences its `manifest.json` asks for, as environment variables (`CONSIGLIERE_PREF_…`). Passwords among those settings are kept in the Keychain, and handed to the command only when it runs.
- **Off:** an empty `~/.consigliere/commands/` folder. Nothing outside that folder can run.

Code: `Sources/ConsigliereCore/Scripts.swift`, `CommandManifest.swift`, `App/Consigliere/Commands/`, `Tools/ScriptTool.swift`.

### Apple's own syncing

Consigliere does not send these itself, but they leave the Mac through iCloud if you use it:

- **The stash** is kept in iCloud Drive (`Consigliere/stash.json`) when iCloud Drive is on, so the iPhone shortcuts can reach it. Otherwise it stays in `~/.consigliere/`.
- **The iPhone shortcut files** (`phone-inbox.txt`, `phone-opened.txt`, `for-phone.txt`) live in the Shortcuts app's iCloud folder, and are only created once the shortcuts have been set up.
- **Notes, reminders and the diary** are made in Apple Notes and Apple Reminders, which sync as they always do.
- **Jobs sync** (Settings → Jobs → Sync, every part off by default). Consigliere talks only to the apps on this Mac, through macOS (EventKit for Reminders and Calendar, AppleScript for Notes); whatever those apps sync, through iCloud or a Google account you added in System Settings, carries it on from there.
  - *Reminders* (macOS asks once for full access): Consigliere reads the reminders in one list (*Consigliere*, or the one you name), unfinished ones and those finished in the last week, and writes each job there: its title, today's date and time if it has one, its length and *skipped* in the notes, and whether it is done. It changes or deletes only reminders in that list. It also remembers which list it used (an identifier in the app's preferences).
  - *Calendar* (macOS asks once for full access, only when a calendar is picked): it writes one event per job with a time (the job's title, time and length) into that calendar, and reads that calendar's events for today and the next two days to avoid making one twice. Nothing else in your calendars is read.
  - *Notes* (macOS asks once to let Consigliere control Notes): it writes one note per day with the day's job titles, ticks and times, and keeps the note's identifier in `jobs.json`.
- **Timers** are started in the Clock app through two Shortcuts you make yourself, when they exist.

## What stays on the Mac

These are read on the Mac and never sent anywhere:

- **Keys you press.** The tap shortcuts watch only the modifier keys (Command, Control, Option, Shift) going down and up, and only the fact that some other key or a click happened, never which key. Nothing is stored. `~/.consigliere/keys.log` records whether the listener is on and each double tap it noticed, never other keys.
- **The front browser tab.** Its address and title are read only when you use the save gesture or **mark my place**, through AppleScript, which macOS asks you to allow once.
- **The clipboard.** Read only for an Ask question containing *this* or *these* (sent to the Ask provider, as above), and written only when you click **Copy** on an answer.
- **A picture you upload for the character.** Its background is cut out by macOS itself (Vision), on the Mac, and the frames made from it are saved in `~/.consigliere/characters/`. The picture is never sent anywhere.
- **Whether you are using the Mac.** The character checks how many seconds since the last key or mouse event, so he leaves you alone when you are away. The number of seconds only, never what was typed.
- **Spotify's sound, for the moving bars.** While the bars beside the closed notch show, a Core Audio tap listens to the Spotify app only, never the microphone or other apps. Each slice becomes four loudness numbers and is thrown away. Nothing is stored, logged or sent. macOS asks once to allow it.
- **Your Focus mode**, through a Focus filter you add yourself, to keep the character in the notch.

## What is stored locally

Everything is plain text in `~/.consigliere/`, readable by you (and by anything running as your user):

| File | What it holds |
|---|---|
| `config.json` | every setting and every entry; no keys |
| `usage.json` | how often you open each thing |
| `line-state.json` | which lines he said recently |
| `captures.json` | the last 50 notes and reminders made from the notch |
| `jobs.json` | today's jobs and what is owed; with sync on, also the identifiers of each job's reminder and event, what its reminder last said, and the day's Notes note |
| `catalog-migrations.json` | which built-in commands have already been offered |
| `ask-spending.json` | this month's Ask and smart-jobs spending count |
| `spotify-library.json` | your Spotify library, for the player (only when logged in) |
| `lyrics/` | one small file per song whose words were looked up |
| `images/` | images you dropped on the notch |
| `stash.json` | the stash, only when iCloud Drive is off |
| `character/` | your own drawn character frames, if any |
| `characters/` | the characters made from pictures you uploaded, one folder of frames each |
| `commands/` | your own commands (programs you put there), and their `manifest.json` files |
| `command-preferences.json` | the text and checkbox settings your commands ask for (passwords are in the Keychain instead) |
| `notch.log`, `music.log`, `flip.log`, `keys.log`, `gnani.log` | step-by-step logs for when something goes wrong. Never a key or a token. `music.log` includes the words of the last `play …`. |

A timer started through the Clock shortcut writes its length (a number) to a temporary file, `consigliere-timer.txt`, in the system's temporary folder.

## Keys and tokens

The Ollama key, the Anthropic key, the Gnani key, the Spotify Client ID and secret, the Spotify refresh token, and any password a command of yours asks for are all kept in the macOS Keychain (`AskClient.Keychain`), under the service `io.github.adisharma200606-star.consigliere`. They are never written to a file or a log. Clearing a key field in Settings removes it from the Keychain.

## What Consigliere never does

- No analytics, no telemetry, no crash reporting, no tracking of any kind. There is no Consigliere server.
- No reading of your screen or window contents, and no screenshots.
- No record of what you type in other apps.
- No microphone, except while you hold the talk key.
- No sending of anything that is not listed above.

The phone prototype in `prototype/` is a separate web page and is not covered here. Its Ask runs through your Claude account in the browser.
