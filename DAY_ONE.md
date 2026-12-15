# Day one: from a fresh Mac to Consigliere running

This takes about an hour, and most of it is waiting for Xcode to download. You type a few commands in Terminal; nothing else needs programming.

**You need:** a Mac with macOS 13 or later. A MacBook with a notch shows the full thing; on any other screen Consigliere appears as a small floating pill at the top of the screen.

**If you use Claude Code**, you can open it in the cloned folder (step 2) and say: *"Read CLAUDE.md, then take me through DAY_ONE.md one step at a time. Run the commands yourself and explain what you are doing."* It can read build errors and fix them; a normal chat can only advise.

---

## 1. Install Xcode and Homebrew (about an hour, mostly downloading)

1. **Xcode**, from the App Store. It is large. When it finishes, open it once and accept what it asks (it installs its command-line tools, which include `git`).
2. **Homebrew**, a tool that installs other tools. Follow the one-line instructions at [brew.sh](https://brew.sh) in Terminal.
3. **Optional, but it saves you trouble later:** in Xcode → Settings → Accounts, click **+** and add your Apple ID. It is free. *Why:* macOS remembers permissions (microphone, Accessibility, controlling your browser) per signed app. With an Apple ID added, the install script signs every build the same way, so macOS keeps those permissions across updates. Without it, macOS may ask again after each update.

## 2. Get the code

In Terminal:

```bash
git clone https://github.com/adisharma200606-star/consigliere.git ~/Code/consigliere
```

That makes a folder `~/Code/consigliere` with everything in it.

## 3. Install XcodeGen

```bash
brew install xcodegen
```

XcodeGen turns `App/project.yml` into the Xcode project. The project itself is not kept in git: it is made fresh on every build, so Xcode's own edits to it can never get in the way of an update. (The install script installs XcodeGen by itself if it is missing, as long as Homebrew is there.)

## 4. Build and install

```bash
~/Code/consigliere/scripts/install.sh
```

It does four things and says each one as it goes:

1. gets the newest code from GitHub (`git pull`),
2. makes the Xcode project with XcodeGen and builds a Release copy (the first build takes a few minutes),
3. signs it (with your Apple Development identity if you did step 1.3, otherwise "ad hoc"),
4. puts it in `/Applications` and starts it.

If the build fails, it prints the error lines and keeps the full log in `App/build.log`. Those lines are what to paste into an issue or to Claude.

When it is running you will not see a window or a Dock icon. That is correct: it lives in the notch, and its head sits in the menu bar.

## 5. The first-run setup

The very first time Consigliere starts on a Mac, a small dark window appears. (It only appears when `~/.consigliere/config.json` did not exist yet, so a Mac that has run Consigliere before never sees it.)

**Page one, "Before we start."** Three rows:

- **web pages:** where links open. **the mac's default** is your usual browser. **search** and **brave** are offered only if those browsers are installed. Brave can open each site in a profile of its own (see "Which browser web pages open in", `docs/GUIDE.md` section 2).
- **talking:** the language he listens for when you hold the talk key. Leave it empty for your Mac's own language, or type one such as `en-in`, `en-gb` or `hi-in`.
- **⌘ ⌘:** the keyboard shortcuts. Tap Command twice to open the box, tap Control twice to save the page in front, hold the right Option key to talk. ⌥Space also opens the box, always. The taps need the Accessibility permission, which the next page asks for.

Press **next**. The choices are saved in `config.json`, exactly as Settings would save them.

**Page two, "What he needs."** Nothing is asked before this page: here each permission gets one line saying what it is for, and macOS's own prompt appears only when you press its **allow** button. **the taps** is Accessibility (he only notices that a key went down, never which one); switch Consigliere on in the System Settings page that opens, and the taps work at once, with no restart. **talking** is the microphone and speech recognition, for hold-to-talk. **later** lists what macOS asks for the first time you use it (Reminders, Notes, Calendar, Spotify, your browser). A tick shows once something is allowed. **skip** is fine: hold-to-talk asks the first time you hold the key instead.

**Page three, "Teach him a name."** It lists what already opens (YouTube, Gmail, Google, GitHub, Spotify, Downloads, and every app on your Mac by its name) and offers to add one web page of your own: a **name** (say `news`) and what it **opens** (say `bbc.com/news`). The line underneath shows exactly what to type afterwards. Press **add it**, or **skip**.

Then three short slides explain the basics. You can see them again any time by typing `help`.

Everything on these pages is also in Settings, so nothing here is final.

## 6. Permissions

Nothing is asked at launch. Accessibility, the microphone and speech recognition are explained and asked for on the setup's "What he needs." page (or, if you skipped it, the first time you hold the talk key); everything else is asked the first time it is needed. Say yes to the ones for the features you want. If you said no by mistake, everything is in **System Settings → Privacy & Security**.

| It asks for | When | Needed for | Where to change it |
|---|---|---|---|
| Accessibility | the **allow…** button in setup or in Settings → General | the tap shortcuts (⌘ ⌘, ⌃ ⌃, hold right ⌥) | … → Accessibility |
| Microphone, Speech Recognition | the **allow** button in setup, or the first time you hold the talk key | hold-to-talk | … → Microphone, … → Speech Recognition |
| Controlling your browser | the first time you save the page in front | saving a page, "mark my place" | … → Automation |
| Controlling Notes | the first `note …` or `diary …` | notes, the diary | … → Automation |
| Reminders | the first `remind me …` | reminders | … → Reminders |
| Controlling Spotify | a few seconds after Consigliere starts, if Spotify is installed | music | … → Automation |
| System Audio Recording | the first time music plays with the bars beside the notch | the bars moving with the beat (optional) | … → Screen & System Audio Recording |

## 7. A short smoke test

Open the box with ⌘ ⌘ (or ⌥Space) each time. Tick these off:

- [ ] `yt` + Enter opens YouTube in your browser, well under 1.5 seconds after Enter. A short line shows under the notch, sometimes spoken, and the notch closes by itself.
- [ ] `gmail` opens Gmail. `dl` opens your Downloads folder.
- [ ] `yt lofi` opens YouTube's search results for "lofi".
- [ ] `timer 1`: the time counts down beside the notch, and after a minute he tells you it is done. (It is his own countdown. To have timers run in the Mac's Clock app instead, make the two shortcuts in `docs/GUIDE.md` section 7.)
- [ ] `note testing` makes a note in Apple Notes.
- [ ] `jobs read 30 min, call mom by 10pm`: he says back what he understood. Then `jobs` on its own shows the list; tick one off.
- [ ] `flip`: the screen turns upside down. `flip` again puts it back. (`flip 90` and `flip 270` lay it on its side.)
- [ ] Drag a link onto the notch: a sound and a line say it is saved. Click the notch: something you saved comes back.
- [ ] Right-click his head in the menu bar: the menu shows Music, Settings…, Mute him, Check for Updates… and Quit Consigliere.

If something misbehaves, look in `docs/GUIDE.md` section 18 ("When something goes wrong") first, then `BLIND_SPOTS.md`, which lists every guess the code makes about macOS and what to try if it is wrong.

## 8. Optional extras

None of these is needed for the rest to work.

- **A better Italian voice.** System Settings → Accessibility → Spoken Content → System Voice → **Manage Voices…** → Italian. The larger "Enhanced" or "Premium" ones sound far better. Then type `settings` → **Voice and sound** and pick it.
- **Ask** (short answers to questions typed in the box) needs your own API key from **Ollama** or **Anthropic**. Both are paid services: see [Ollama's pricing](https://ollama.com/pricing) and [Anthropic's pricing](https://www.anthropic.com/pricing). Nothing is hosted or paid for by this project; questions go straight from your Mac to the company you pick. Type `settings` → **Ask**, choose the **Provider**, and paste the key. It is kept in the Mac's Keychain. Details: `docs/GUIDE.md` section 10.
- **Spotify in the notch** needs a Spotify developer app of your own (free to make) and a login: `docs/GUIDE.md` section 23.
- **Start at login.** System Settings → General → Login Items → **+** → Consigliere (in Applications).

## Updating, from now on

Run the same script again:

```bash
~/Code/consigliere/scripts/install.sh
```

It gets the newest code, makes the Xcode project, builds, signs, replaces the app in Applications and starts it. See "Updating to a new version" at the end of `docs/GUIDE.md`.

## For people changing the code

- `swift test` at the repo root runs the Swift tests, and `node --test reference-js/*.test.js` the JavaScript ones (needs Node.js: `brew install node`). How they fit together is in `CONTRIBUTING.md`. **Never edit anything in `fixtures/` by hand:** those files are written by the JavaScript tests.
- To work in Xcode: `cd ~/Code/consigliere/App && xcodegen generate && open Consigliere.xcodeproj`, then build and run the **Consigliere** scheme.
- Every push to `main` builds and tests on GitHub's cloud Mac (`.github/workflows/ci.yml`).
