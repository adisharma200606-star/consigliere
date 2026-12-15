<div align="center">

<img src="assets/logo.png" width="148" alt="Consigliere's icon: a faceless figure in shadow under a black hat with a red band, amber eyes, a dark suit and a red tie">

# Consigliere

**He lives in your MacBook's notch. You say the name; he takes care of it.**

Type or say the name of a thing and it opens. Drop something on the notch and he keeps it.<br>
Click the notch and one saved thing comes back. Then a short line, in an Italian accent.

[![Latest release](https://img.shields.io/github/v/release/adisharma200606-star/consigliere?label=download&color=b22222)](https://github.com/adisharma200606-star/consigliere/releases/latest)
[![CI](https://github.com/adisharma200606-star/consigliere/actions/workflows/ci.yml/badge.svg)](https://github.com/adisharma200606-star/consigliere/actions/workflows/ci.yml)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
![macOS 13+, Apple silicon](https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Apple%20silicon-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%C2%B7%20AppKit-F05138?logo=swift&logoColor=white)
![Tests](https://img.shields.io/badge/tests-275-brightgreen)

[Download](https://github.com/adisharma200606-star/consigliere/releases/latest) · [Install](#install) · [What he does](#what-he-does) · [Privacy](#privacy) · [Questions](#questions) · [The guide](docs/GUIDE.md) · [Contributing](#contributing)

</div>

<p align="center">
  <a href="assets/demo.mp4"><img src="assets/demo.gif" width="880" alt="Consigliere in use: the MacBook notch opens into a box, a name is typed and the page opens while his line appears; the Spotify player drops out of the notch, a job is ticked off, and his head waits in the menu bar"></a>
  <br><sub><a href="assets/demo.mp4">Watch it as a video (MP4)</a></sub>
</p>

> *You got a notch. Up there all day, doing nothing. Me, I live in that notch, and I do favours. You want something open, it's open. You want something kept, I keep it. You owe somebody a job, I remember. Nobody asks questions.*

---

## What he does

- **Opens anything by its name.** Sites, apps, folders. `yt`, `gthb`, `gnail`: typos and lazy spelling forgiven.
- **Listens.** Hold a key, say "YouTube", let go.
- **Keeps things for you.** Drag a link, text, image or file onto the notch. Click the notch and he hands **one** back.
- **Runs the day's jobs.** A to-do list where every job knows what to open. Unfinished ones are *owed*, never a streak.
- **Plays your Spotify** in a player that drops out of the notch, with the words lighting up as they are sung.
- **Talks back,** but only after you do something. He never speaks first.

It is a native macOS app (Swift, SwiftUI, AppKit), free and open source under GPL-3.0. No account, no server, no analytics.

---

## The favours

### Name it, and it's done

<sub>*"I know a guy. He opened it."*</sub>

Double-tap **Command** (or press **⌥Space**). The notch grows into a box. Type, press Enter, it opens, the notch closes.

| You type | You get |
|---|---|
| `yt` · `you` · `y` | YouTube (a nickname, or just the start of the name) |
| `ym` | YouTube Music (first letters) |
| `ytb` · `gthb` | YouTube, GitHub (dropped letters forgiven) |
| `gnail` · `goggle` | Gmail, Google (typos forgiven) |
| `yt berserk amv` | YouTube's search results |
| `open the downloads folder` | ~/Downloads (filler words are dropped) |
| `calc`, or any installed app | that app, with no setup |

When two things match equally well, the one you open more often wins. **If he is not sure, he does not guess:** a weak match shows a `?` and waits for Enter. Pages open in your default browser, or in one you pick in Settings.

<p align="center"><img src="assets/readme/box.png" width="720" alt="The notch opened into a dark box with a short name typed in it and the best matches listed underneath like a track list, the top one highlighted"></p>

### Talk to him

<sub>*"Say no more."*</sub>

Hold the **right Option** key, say the name, let go. Letting go is what ends it, so there is no button to tap and no wake word. What you say goes through the same matcher, which already forgives the usual mishearings ("you to", "get hub").

Out of the box it uses Apple's speech recognition: on the Mac itself when your language supports it, otherwise macOS sends the audio to Apple.

**Gnani's Vachana.** Voice can also run on [Gnani](https://gnani.ai)'s Vachana speech-to-text, which I used while building this feature and which is built for Indian English, Hindi and the two mixed. To try it, turn on **Settings → General → Talking → Hear me with Gnani**, get a key at [app.gnani.ai](https://app.gnani.ai), and paste it into the field that appears. Apple still listens while you hold the key; when you let go, the clip goes to Gnani once, and if Gnani has no key, fails or takes longer than 3 seconds, Apple's words are used. So it can't make talking worse, only, at worst, a little slower. It is off by default. Details: [the guide, section 3](docs/GUIDE.md#hearing-you-with-gnani).

<p align="center"><img src="assets/readme/voice.png" width="720" alt="The notch listening while the talk key is held, the spoken words appearing in the box as they are said"></p>

### The vault

<sub>*"In the vault."* · *"From the vault, for you."*</sub>

Other save-for-later tools make you go and look. Nobody goes and looks. So he hands things back at the moment you were about to wander off anyway.

- **Keep:** drag a link, text, image or file onto the notch. Or double-tap **Control** to save the page in front, in Search, Brave, Chrome, Arc, Edge or Safari. No folders, no tags, no questions.
- **Get back:** click the notch, or type `bored`. **One** thing opens. An **another** button shows for a few seconds.
- **Fair about it:** nothing you opened comes back twice, recent and old finds take turns so nothing rots at the bottom, and something skipped three times goes to the back.
- **Bookmarks that remember where you stopped.** Make an entry "living", press **⌃⌥M** on chapter 14, and from then on its name opens chapter 14.

There are also [two iPhone Shortcuts](docs/IPHONE.md) for the same stash (not yet tried).

<p align="center"><img src="assets/readme/stash.png" width="720" alt="A link being dragged onto the MacBook notch, which swallows it, with a short line confirming it was kept"></p>

### Timer

<sub>*"Go. I'll tell you when."*</sub>

`timer 25`, `timer 1h30`, `timer 1:30`, `10 min timer`, `set a timer for 90 seconds`: he reads them all. The time left sits beside the closed notch; click it for pause, +1 min, +5 min and cancel, and he tells you when it ends. Type just `timer` to pick a length with + and −.

Prefer the Mac's own Clock app in the menu bar? Make two small Shortcuts ([the guide shows how](docs/GUIDE.md#7-the-timer)) and timers go there instead.

<p align="center"><img src="assets/readme/timer.png" width="720" alt="A countdown shown beside the closed MacBook notch, and the open timer screen with a draining ring, pause, plus one minute, plus five minutes and cancel"></p>

### Jobs, and what's owed

<sub>*"Paid in full."* · *"The interest is piling up."*</sub>

The day's to-do list, family-business style. Type `jobs` (or click his head in the menu bar) and the checklist opens in the notch.

- **Every job knows what to open.** `read 30 min` opens Books and starts a 30-minute timer when you press **start**. `finish the swift course` opens your course entry. If he can't tell, whatever you open next becomes that job's starter, and he remembers the word.
- **Commas add several:** `jobs read 30 min, gym, call mom by 10pm`.
- **Tick one off** for a small pixel explosion. Unfinished jobs carry over to tomorrow as *owed 2 days*. Nothing counts a streak.
- **His head lives in the menu bar.** With a job active he moves for a few seconds about once a minute; with none, he sits still. Click him for the list. He does not fly out to nag you.
- **Optional:** folders, the list opening by itself once a day at a time you pick, and smart sorting by your Ask model. All off until you switch them on.

<p align="center"><img src="assets/readme/jobs.png" width="720" alt="The jobs checklist open under the notch, with jobs, start buttons and an add line, and his small head in the menu bar"></p>

### Music for the boss

<sub>*"The band is playing."*</sub>

Double-tap **Shift** (or type `music`) and a Spotify player drops out of the notch: the cover, the song, ♥, a progress bar, and Recent, Playlists, Liked, Albums, Artists and Search. Spotify itself stays hidden in the background.

- **Lyrics:** one button swaps the cover for the words, lighting up each line as it is sung (from [LRCLIB](https://lrclib.net), an open lyrics database).
- **Beside the notch:** while a song plays, a tiny cover and bars that move with the beat sit next to the closed notch.
- **From the box:** `play beabadoobee`, `pause`, `next`, `louder`, `volume 30`. Your own playlists and artists are found first.
- **Apple Music** works too, from the box (it searches your library); the player is Spotify only.

Spotify needs a free developer app of your own (Spotify's rules since February 2026, not ours); **Settings → Music → Connect Spotify** walks you through it in about two minutes. There is also a click-wheel look, one setting away.

<p align="center"><img src="assets/readme/music.png" width="720" alt="The Spotify player hanging from the notch with album cover, song title, heart and playback buttons, and the lyrics view with the current line lit up"></p>

### Turn the world upside down

<sub>*"Flipped. Like a pancake."*</sub>

`flip` (or `180`) turns the built-in screen upside down. `flip 90` and `flip 270` lay it on its side. Say it again and it's upright. It works with an HDMI screen plugged in, and checks that the screen really turned before he says a word.

macOS has no public way to do this, so it uses the same private framework System Settings uses. A macOS update could break it; that's also why this app will never be in the Mac App Store.

<p align="center"><img src="assets/readme/flip.png" width="720" alt="A MacBook screen turned upside down after typing flip, with Consigliere shown as a small floating pill at the top"></p>

### Him, in the notch

<sub>*"You called, boss."* · *"You throw like my cousin."*</sub>

One small character lives in the notch. Out of the box he's a pixel dragon. He never leaves on his own. Type `pet` and he flies out to be played with:

- rub the cursor over him for pixel hearts;
- drag and throw him: he tumbles, bounces off the screen edges, sees stars, grumbles;
- right-click for **Follow me** and **Fetch**, or type `go home`.

Left alone for 12 seconds he goes home; after 45 seconds, he goes home regardless. A macOS Focus filter can keep him in the notch.

**Any picture can be him.** Settings → Advanced → Character → **Upload a picture…**: a sticker, a drawing, a photo of your dog. The background is cut out on your Mac (on macOS 14 and later; on 13, only plain backgrounds), and he bobs and wobbles. Animated GIFs and hand-drawn frames work too.

<p align="center"><img src="assets/readme/character.png" width="720" alt="The small pixel character out of the notch on the desktop, with pixel hearts rising as the cursor rubs over him"></p>

### Bring your own guys

<sub>*"At your service."*</sub>

A small program of your own, in any language, can run by name. Put it in `~/.consigliere/commands/`, add one line to the config, and `hello rome` runs it:

```sh
#!/bin/sh
echo "Ciao, ${1:-amico}. It is $(date +%H:%M)."
```

What it prints becomes his line, or a list to pick from. Nothing outside that folder can ever run. How to write one: [`docs/COMMANDS.md`](docs/COMMANDS.md).

<p align="center"><img src="assets/readme/commands.png" width="720" alt="A command of your own typed into the notch box and its printed output shown as his line"></p>

### Ask the professor

<sub>*"I asked the professor."*</sub>

The box is also an address bar for questions. `how do i undo a git commit?` or `what is a closure` comes back as at most three plain sentences in the notch, with any command on its own line and a **Copy** button.

- **Bring your own key,** for [Ollama](https://ollama.com/pricing) (its cloud; nothing runs on your Mac) or [Anthropic](https://www.anthropic.com/pricing). Both are paid services; follow the links for their prices. Nothing is hosted by me: the question goes straight from your Mac to the company you picked.
- `explain this` sends what you last copied. Without *this* or *these*, your clipboard is never read.
- An exact name always beats a question, and a monthly budget can be set (0 means no limit).
- It can't look things up, so it doesn't know today's news. For anything that matters, check.

<p align="center"><img src="assets/readme/ask.png" width="720" alt="A question typed into the notch and a three-sentence answer below it, with a command on its own line and a Copy button"></p>

### The paperwork

<sub>*"It's in the little black book."*</sub>

- `note buy new strings` makes an Apple Note.
- `remind me to call mom tomorrow at 5` makes an Apple Reminder for 17:00, which reaches your iPhone through iCloud. The notch echoes what it understood (**call mom · Tomorrow 17:00**) so a misread never slips by.
- `notes` and `reminders` show a quick glance; tick reminders off right there.
- `diary long day, good one` adds a timestamped line to one Apple Note per day.

### The mouth on him

<sub>*"Badabing. She's open."*</sub>

**401 lines in 56 categories,** read in English by a macOS Italian voice. Every line is eight words or fewer, about the task or about you, and never advice. Open YouTube and you usually get a YouTube line, and he never repeats any of his last five in a category. The text always shows; a dial decides how often he also says it out loud, and **Mute** is in the menu.

---

## Shortcuts

| Do this | It does |
|---|---|
| Double-tap **Command** (or **⌥Space**) | open the box |
| Hold the **right Option** key | talk; let go to run it |
| Double-tap **Control** (or **⌃⌥S**) | save the page in front |
| Double-tap **Shift** | open the music player |
| **⌃⌥M** | move a living bookmark to the page you're on |
| Click the notch | get one saved thing back |

The double taps need the Accessibility permission (the setup asks for it). They only notice a modifier key pressed and released on its own, never which other keys you type. The double taps can be switched off, and the other hotkeys changed, in Settings.

---

## Install

You need **macOS 13 or later** on a Mac with **Apple silicon** (M1 or later; the download is built for those only). A MacBook with a notch shows the full thing; anywhere else it appears as a small floating pill at the top of the screen.

### Good to know first

**Consigliere is free.** No account, no subscription, nothing to pay, and it never asks for money. Opening things, the vault, jobs (with Reminders, Calendar and Notes), the timer, flip, talking to him with Apple's speech recognition and his voice all work straight away.

A few extras plug into other companies' services. Those need a key of your own from that company, because that is how their services work, not because Consigliere charges anything:

| Extra | What you need | Why |
|---|---|---|
| **The Spotify player** in the notch, and `play` by song name | A free Spotify developer app (about two minutes; **Settings → Music → Connect Spotify** walks you through it) and Spotify Premium | Spotify's rules, sorry, not ours. Since February 2026 one app's key works for only five people, and only companies can lift that, so a key built into Consigliere would fail for nearly everyone. Play, pause and skip work without it. |
| **Ask** (questions answered in the notch) | Your own [Anthropic](https://www.anthropic.com/pricing) or [Ollama](https://ollama.com/pricing) API key | You pay them directly for what you use. Nothing is hosted by this project. |
| **Gnani** for hold-to-talk (better with Indian English and Hindi) | Your own key from [app.gnani.ai](https://app.gnani.ai) | Optional; Apple's speech recognition works without it. |

All keys stay in your Mac's Keychain and go only to the company they belong to.

### Download it

Get the `.dmg` from the [latest release](https://github.com/adisharma200606-star/consigliere/releases/latest), open it and drag Consigliere to Applications.

The app is **not notarised**, because notarising needs a paid Apple developer account and this project does not have one. It is signed "ad hoc" instead, so the first time you open it macOS says it cannot check the app and will not open it. On macOS 15 and later, right-click → **Open** no longer gets past this. Instead, either:

- try to open it once, then go to **System Settings → Privacy & Security**, scroll down to the message about Consigliere, click **Open Anyway**, and confirm; or
- run this in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Consigliere.app
```

`SHA256SUMS.txt` on the release page lets you check the download. A downloaded copy checks for new versions once a day and offers them (Sparkle, with every update signed; see [`docs/RELEASING.md`](docs/RELEASING.md)). **There is no Homebrew cask:** Homebrew only accepts notarised apps.

### Build it from source

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen), which turns `App/project.yml` into the Xcode project (the project itself is not kept in git).

```bash
brew install xcodegen
git clone https://github.com/adisharma200606-star/consigliere.git ~/Code/consigliere
~/Code/consigliere/scripts/install.sh
```

That makes the Xcode project, builds a Release copy, signs it, installs it in `/Applications` and starts it. Run the same script again to update; a copy built this way never updates itself through Sparkle. To work on it in Xcode instead: `cd App && xcodegen generate && open Consigliere.xcodeproj`. From a fresh Mac, [`DAY_ONE.md`](DAY_ONE.md) walks through every step, including the permissions.

### First run

A short setup asks which browser pages open in and which language to listen for, then explains each permission in one line before macOS asks for it: nothing pops up at launch. Then double-tap **Command** and type `help` for a three-slide tour. Settings are behind the gear in the open notch, or type `settings`.

---

## Privacy

<sub>*What happens in the family stays in the family.*</sub>

No account, no server, no analytics, no telemetry. Nothing reads your screen or records what you type in other apps. The microphone is only on while you hold the talk key. Every key (Ollama, Anthropic, Gnani, Spotify) lives in the macOS **Keychain**, never in a file or a log.

Things only leave your Mac when you set them up and use them:

| What | Sent to | What is sent, and when |
|---|---|---|
| **Ask** | Ollama or Anthropic, with your key | your question (plus your clipboard only if you wrote *this*), when you press Enter on it |
| **Smart jobs** (off by default) | your Ask provider | a new job's title, the names of your things and your folder names, only when the plain rules can't place the job |
| **Gnani** (off by default) | `api.vachana.ai`, with your key | the clip you just spoke (at most 30 seconds, kept in memory only, never on disk), the language, and the names of your things as hints, once, when you let go of the talk key |
| **Apple's speech recognition** | Apple, by macOS | your voice, only when your language can't be recognised on the Mac itself |
| **Lyrics** | LRCLIB, no key | the song's title, artist, album and length, only while the lyrics view is showing |
| **Spotify** | Spotify, with your login | your library and searches, for the player and `play …` |
| **Updates** | GitHub | a daily check for a new version, in downloaded copies only |

Commands you add yourself can use the network as they like, and the stash, notes and reminders sync through iCloud if you use it. The full list, with the code behind each line and how to switch each one off, is in [`PRIVACY.md`](PRIVACY.md).

---

## Questions

<sub>*"You got a question, you ask me."*</sub>

<details>
<summary><b>macOS says the app "cannot be opened" because Apple cannot check it.</b></summary>

Expected, once. The app is not notarised (that needs a paid Apple developer account). Try to open it, then **System Settings → Privacy & Security → Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/Consigliere.app`. Details under [Download it](#download-it).
</details>

<details>
<summary><b>Does it cost anything?</b></summary>

No. The extras that use other companies' services need a key of your own from them, and you pay them, not this project, if their service costs money. See [Good to know first](#good-to-know-first).
</details>

<details>
<summary><b>My Mac has no notch. Does it still work?</b></summary>

Yes. Without a notch (an older MacBook, or an external screen) he appears as a small floating pill at the top of the screen instead.
</details>

<details>
<summary><b>Does it run on an Intel Mac?</b></summary>

The download is built for Apple silicon only, so no. Building it from source on an Intel Mac has not been tried.
</details>

<details>
<summary><b>Double-tap Command does nothing.</b></summary>

The tap shortcuts need the Accessibility permission. Settings → General → Shortcuts → **Allow…** (or System Settings → Privacy & Security → Accessibility). ⌥Space opens the box without it.
</details>

<details>
<summary><b>macOS asks for permissions again after an update.</b></summary>

macOS remembers permissions per code signature, and without a paid Apple developer account each release is signed "ad hoc", so macOS may see an update as a new app. Allow them again, or switch Consigliere off and on in the list in System Settings → Privacy & Security. [`docs/RELEASING.md`](docs/RELEASING.md) has the long version.
</details>

<details>
<summary><b>His head isn't in the menu bar.</b></summary>

The menu bar is probably full, so macOS hid him. ⌘-drag other icons out, or quit an app or two. More fixes: [When something goes wrong](docs/GUIDE.md#18-when-something-goes-wrong).
</details>

<details>
<summary><b>Why isn't it in the Mac App Store, or on Homebrew?</b></summary>

`flip` uses a private macOS framework and the app is not sandboxed, which the App Store does not allow. Homebrew only accepts notarised apps.
</details>

<details>
<summary><b>How do I remove it completely?</b></summary>

Right-click his head in the menu bar → **Quit Consigliere**, then drag `/Applications/Consigliere.app` to the Bin. Your settings, jobs and logs are in `~/.consigliere/` (delete the folder to forget everything); with iCloud Drive on, the stash is in iCloud Drive's `Consigliere` folder. Keys are in the Keychain under `io.github.adisharma200606-star.consigliere` (open Keychain Access and search for it).
</details>

<details>
<summary><b>Something else is wrong.</b></summary>

Look at [When something goes wrong](docs/GUIDE.md#18-when-something-goes-wrong) in the guide, then [`BLIND_SPOTS.md`](BLIND_SPOTS.md). Still stuck? [Open an issue](https://github.com/adisharma200606-star/consigliere/issues/new/choose); the form asks for what's needed.
</details>

---

## How it's built

- **The brain is separate from the app.** Everything that decides something (what you meant, which saved thing comes back, which line he says, when a job is due) lives in `ConsigliereCore`, a Swift package with no UI. The app around it is deliberately thin.
- **Written twice, checked on every push.** Behaviour is specified first in plain JavaScript (`reference-js/`), whose tests write golden fixtures; the Swift must reproduce them exactly. **116 JavaScript + 159 Swift = 275 tests**, run on GitHub's cloud Mac, which also builds the whole app.

```bash
node --test reference-js/*.test.js   # the specification
swift test                           # the Swift brain against the golden fixtures
```

File by file: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

---

## Contributing

<sub>*Want in? There are rules.*</sub>

Issues and pull requests are welcome. Read [`CONTRIBUTING.md`](CONTRIBUTING.md) first: a short list of product rules (the action comes first, under 1.5 seconds, nothing to memorise, he never speaks first) decides what gets in. Changes to behaviour go into the JavaScript reference first, then the Swift. New feature ideas go on the [parked list](docs/GUIDE.md#ideas-that-are-parked). Bugs and ideas have their own [issue forms](https://github.com/adisharma200606-star/consigliere/issues/new/choose). Everyone here follows the [code of conduct](CODE_OF_CONDUCT.md). Security problems go through a private report, not an issue: [`SECURITY.md`](SECURITY.md).

---

## Built with

- **Swift, SwiftUI and AppKit**, plus a small Objective-C bridge for screen rotation
- [**DynamicNotchKit**](https://github.com/MrKai77/DynamicNotchKit) by Kai Azim (MIT), vendored with three small patches for the glow, rim and grain
- [**HotKey**](https://github.com/soffes/HotKey) by Sam Soffes (MIT), for global hotkeys
- [**Sparkle**](https://github.com/sparkle-project/Sparkle) (MIT), for signed updates to downloaded copies
- **Apple Speech** or [**Gnani Vachana**](https://gnani.ai) for hearing you
- [**LRCLIB**](https://lrclib.net) for lyrics
- [**Ollama**](https://ollama.com) or [**Anthropic**](https://www.anthropic.com) for Ask, with your own key
- A **JavaScript reference brain** with its own tests, as the specification
- [IBM Plex Mono](https://github.com/IBM/plex) (SIL Open Font License); the sounds, grain and bundled dragon were made for this project
- Written with [Claude Code](https://claude.com/claude-code): I designed, directed and tested it on my MacBook, and Claude wrote most of the code

Ideas, not code, from [Boring Notch](https://github.com/TheBoredTeam/boring.notch), NotchDrop and [Rotator](https://github.com/B-HS/rotator). Licences and details: [`REFERENCES.md`](REFERENCES.md).

---

## More

- [**All the documents**](docs/README.md), in one list, with what each is for.
- [**The guide**](docs/GUIDE.md): every feature and setting, each with an honest status line. [Section 19](docs/GUIDE.md#19-what-is-confirmed-and-what-is-not) says what is confirmed in daily use and what is only tested.
- [**Decisions**](docs/DECISIONS.md): why things are the way they are, with dates.
- [**Architecture**](docs/ARCHITECTURE.md): how the code fits together.
- [**Blind spots**](BLIND_SPOTS.md): every assumption that couldn't be checked without hardware, and what to try if it's wrong.
- [**Changelog**](CHANGELOG.md) · [**Privacy**](PRIVACY.md) · [**Day one**](DAY_ONE.md) · [**Your own commands**](docs/COMMANDS.md)
- [**The long version of this page**](https://github.com/adisharma200606-star/consigliere/blob/a0f368404d2ddd90e04641ae4a8a9009a6249021/README.md): the problem, the rules and what they killed, engineering decisions, three bugs and how they died, how it was made without a Mac, and the numbers.

## Licence

GPL-3.0. See [`LICENSE`](LICENSE).

---

<div align="center">

Made by **Adi Sharma**

<sub>*Made for one person. Shared because the process might be useful to the next one.*</sub>

</div>
