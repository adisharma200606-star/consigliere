# Consigliere — the guide

Everything Consigliere does, how to use it, and how to change it. Written for you, not for programmers.

**Read this first:** this guide describes how each feature *will* behave, and it is also the checklist the app is being built against. Each section starts with a **Status** line so you always know what is real today:

- **Brain tested** — the logic exists, runs, and passes tests (in JavaScript, in `reference-js/`).
- **Swift written** — the same logic is ported to Swift for the Mac. It passes a syntax check. It has not been compiled yet.
- **Mac app builds** — the part you see and touch on the Mac exists and compiles cleanly on GitHub's cloud Mac. It has never been *run*, so treat it as a first draft until day one is done.

When the app runs on your Mac, every Status line gets updated and anything that turned out different gets rewritten. If the guide and the app ever disagree, that is a bug in one of them. Tell me.

---

## Contents

1. [What it is](#1-what-it-is)
2. [Opening things](#2-opening-things)
3. [Talking instead of typing](#3-talking-instead-of-typing)
4. [Saving things (the stash)](#4-saving-things-the-stash)
5. [Getting things back](#5-getting-things-back)
6. [Bookmarks that remember where you stopped](#6-bookmarks-that-remember-where-you-stopped)
7. [The tuner](#7-the-tuner)
8. [The timer](#8-the-timer)
9. [Notes and reminders](#9-notes-and-reminders)
9½. [Flipping the screen](#9-flipping-the-screen)
10. [Ask](#10-ask)
11. [The voice](#11-the-voice)
12. [Sounds and touch](#12-sounds-and-touch)
13. [Adding your own things](#13-adding-your-own-things)
14. [Look and feel](#14-look-and-feel)
15. [Hotkeys](#15-hotkeys)
16. [The config file, key by key](#16-the-config-file-key-by-key)
17. [Where your files live](#17-where-your-files-live)
18. [When something goes wrong](#18-when-something-goes-wrong)
19. [What is built and what is not](#19-what-is-built-and-what-is-not)
20. [Jobs](#20-jobs)
21. [The character](#21-the-character)
22. [The diary](#22-the-diary)
23. [Music](#23-music)
24. [Text replacement in Brave](#24-text-replacement-in-brave)

---

## 1. What it is

Consigliere lives in the notch at the top of your MacBook screen. Most of the time you cannot see it. You call it, it does one thing fast, an Italian voice says a short line, and it disappears.

It follows five rules. They explain most of the choices below.

1. **The action comes first, the voice after.** He never makes you wait for a joke.
2. **Fast.** Under a second and a half from Enter to the thing being open.
3. **Nothing to memorise.** You type the *name* of what you want. There are no commands.
4. **He never speaks first.** He only talks in reply to something you just did, or something you asked him to tell you (like a timer ending). He never leaves the notch on his own: only `pet` brings him out, and not for long (section 21).
5. **One little character, and nothing that watches you.** No streaks, no dashboards, no watching your screen. (The character arrived in version 2; before that the rule was "no face" too.)

---

## 2. Opening things

**Status:** brain tested · in daily use on Adi's Mac since 25 Sep 2026

Press the **open** hotkey. The notch grows into a box. Type the name of the thing. Press Enter. It opens, the notch closes, he says a line.

### You can be lazy

| You type | What happens | Why |
|---|---|---|
| `yt` | YouTube | `yt` is a nickname (an *alias*) for YouTube |
| `you` | YouTube | the start of a name is enough |
| `y` | YouTube | even one letter, if nothing you use more starts with it |
| `code` | VS Code | a later word of the name works too |
| `ytb`, `linkdin` | YouTube, LinkedIn | skipped or missing letters are forgiven |
| `steem`, `cloud` | Steam, Claude | small typos are forgiven |

Up to four matches show under what you type. The top one is what Enter opens. Tap or click another row to open that one instead.

**When two things match equally well, the one you open more often wins.** Type `s` and you get Steam or Spotify depending on which you actually use. It learns this by counting, nothing cleverer.

Open the box and type nothing, and you see the four things you open most.

### Searching inside a site

Type a site's name, then what you want:

- `yt berserk amv` opens YouTube's search results for "berserk amv"
- `g how to tune a guitar` searches Google
- `gh dynamicnotchkit` searches GitHub

This works for any site that has a *search address* set (see [Adding your own things](#11-adding-your-own-things)).

### Extra words are ignored

`open youtube`, `play me some youtube`, `go to gmail`, `open the downloads folder` all work. Words like *open, play, me, some, the, go, to, please, set* carry no meaning, so they are dropped. This matters most when you talk.

### Sites open in Search

**Status:** builds and tests pass (24 Nov 2026) · not yet tried on Adi's Mac

Web pages open in **Search**, the browser, since 24 November 2026: `yt cats`, `gmail`, a saved link pulled back from the notch, all of it. Consigliere asks for Search by its bundle identifier and hands it the address, so it goes there even if the Mac's default browser changes. Search cannot be told a profile, so a page opens in whichever Search window is in front.

To go back to Brave: **Settings → General → Open web pages in → Brave** (or `"browser": "com.brave.Browser"` in the config). Then every site entry's Brave profile counts again, `personal` or `work`, and Brave is launched with that profile directly.

### If he does not know it

If it is a single word he does not know, he shows `?`, says something like "Never heard of it", and nothing opens. Add it (section 13). If it is several words, he treats it as a question (section 10).

---

## 3. Talking instead of typing

**Status:** brain tested (spoken words go through the same matcher) · Mac app builds, never run · needs the Mac's microphone

**Hold** the talk key, say the name, **let go**. Letting go is what tells it you have finished, which is why it is faster than a button you tap.

**With Bluetooth headphones on**, it listens with the MacBook's own microphone, not the headphones'. Using the headphone microphone would drop them into muffled "call quality" sound while music plays. The same goes for any mic that isn't the Mac's own or on a cable (an aggregate device, BlackHole). A wired or USB microphone you plugged in is still used as it is. (Added 15 Nov 2026; rebuilt 6 Dec 2026 after Adi still heard the sound go bad the moment he held the key. Not yet confirmed by listening.)

- Speech is recognised on the Mac itself. Nothing is sent anywhere.
- You do not say "Consigliere". Just say the thing: "YouTube", "open Steam", "timer ten minutes".
- Mishearings are handled: "you to", "get hub", "what's app", "linked in" all land correctly.
- **If he is not sure, he does not guess.** He shows his best guess with a `?` and waits for Enter. Opening the wrong thing is worse than opening nothing.

Expect to type more than you talk. Typing `yt` is faster than speaking, and it works in class.

---

## 4. Saving things (the stash)

**Status:** brain tested · Swift written · Mac app builds, never run

You find something good and want it later. Three ways to save it, none of which ask you a single question:

1. **Drag it onto the notch.** A link, some text, an image, a file. The notch swallows it.
2. **Press the save hotkey** (or tap Control twice) while looking at a page in Search, Brave, Chrome, Arc, Edge or Safari. It saves that tab. A private tab in Search gives nothing. No window appears.
3. **From your iPhone:** a share-sheet shortcut. See `docs/IPHONE.md` for the build steps. There is a matching **Bored** shortcut for getting things back on the phone, and both work for someone who only has an iPhone.

There are no folders and no tags. The moment a saving tool asks where something goes, people stop using it.

Saving the same thing twice does not make a duplicate. It just counts as freshly saved.

---

## 5. Getting things back

**Status:** brain tested · Swift written · Mac app builds, never run

This is the half that other "save for later" tools get wrong. They make you go and look. Consigliere hands things back at the moment you were about to go looking for a distraction anyway.

**Click the notch**, or type `bored`. He opens **one** thing you saved.

- For a few seconds a small **another** button shows. Click it and he puts that one back and opens a different one. No commentary.
- Something you opened is never served again.
- He alternates between things from the last two weeks and older things, so old finds do not rot at the bottom.
- Something you skip three times goes to the back of the queue.
- If the stash is empty he says so. No guilt.

---

## 6. Bookmarks that remember where you stopped

**Status:** brain tested · Swift written · Mac app builds, never run

A normal entry always opens the same page. A **living** entry opens wherever you last were.

**Example.** You make an entry called `bat` while on chapter 3 of Absolute Batman, and tick **remember where I left off**. Later you are on chapter 14. You press the **mark my place** hotkey. From now on `bat` opens chapter 14.

How he decides which entry to move:

- **Only living entries ever move.** `youtube` is not living, so pressing the hotkey on a YouTube video never overwrites it.
- If exactly one living entry belongs to the site you are on, he moves it.
- If several do (two manga on the same reader site), he picks the one whose address looks most like the page you are on (`/manga/absolute-batman/...` matches `bat`, not `berserk`).
- If he still cannot tell (two Netflix shows, whose addresses are just numbers), he shows both in the notch and you pick.
- If nothing living belongs to this site, he offers to make a new entry from the page.

Good uses: manga, a course, a long playlist, documentation you are working through, a show.

Limit: he can open the page. He cannot press play or scroll to your line. For Netflix, save the *watch* page and it resumes by itself.

---

## 7. The tuner

**Status:** brain tested (accurate to about a quarter of a cent on test tones) · Swift written · Mac screen and microphone hookup build, never run

**Reworked 10 Nov 2026, not yet confirmed on Adi's Mac.** It used to sit on "pluck a string" with a real instrument: its limits for "loud enough" and "clear enough" were set on computer-made notes, and a guitar through a laptop microphone is quieter and less pure. Those limits are now looser (`minRms` 0.003, `minClarity` 0.7, set in `Brain.setTuning`), and it reads about 23 times a second instead of about 10.

**The screen now:** the note in the middle, **flat** on the left and **sharp** on the right (the one that applies lights up), a scale with a needle and a band for "close enough", and one plain line: `12 cents flat · tighten`, `8 cents sharp · loosen`, or `in tune`. The strings are circles: the one you are playing is ringed, the ones already in tune are filled. The thin bar at the bottom is the microphone's level. **If that bar does not move when you play, the Mac is not hearing the instrument**, and if the microphone permission is off, the screen says so.

Type `tune`, `tuner` or `uke`. The notch becomes a tuner. Pluck a string.

### Reading it

- The **big letter** is the string it thinks you are tuning. It works this out by itself.
- The **needle** shows how far off you are. Left is flat (tune up), right is sharp (tune down). The number is in *cents*; 100 cents is one fret.
- When the needle sits in the middle and holds for about a third of a second, the display flips to **in tune**. It waits that moment on purpose so a passing wobble does not count.
- Strings you have already got right are underlined.
- When **every** string has been in tune once, he says one line ("Bellissimo. She sings."). Once per session, not once per string.

One stray sound (a knock on the desk, a harmonic) will not make it jump to another string. It only switches when two readings in a row agree.

### Tunings

Arrows flip through them.

| Guitar | Strings (low to high) |
|---|---|
| Standard | E A D G B E |
| Half step down | Eb Ab Db Gb Bb Eb |
| Full step down | D G C F A D |
| Drop D | D A D G B E |
| Double drop D | D A D G B D |
| DADGAD | D A D G A D |
| Open G | D G D G B D |
| Open D | D A D F# A D |
| Open E | E B E G# B E |
| Open C | C G C G C E |
| Drop C | C G C F A D |
| Drop B | B F# B E G# C# |
| Drop A | A E A D F# B |

| Ukulele | Strings (4th to 1st) |
|---|---|
| Standard (high G) | G C E A |
| Low G | G C E A, with the G an octave lower |
| Baritone | D G B E |
| D tuning | A D F# B |

**Chromatic** mode shows the nearest note of any kind, with its octave. Use it for anything not in the list, or for other instruments.

### Your own tunings

Add them under `tuner.customTunings` in the config (section 16). Notes are written as letter, optional `#` or `b`, and octave number: `E2`, `F#3`, `Bb3`. Middle C is `C4`.

### Settings

- `tuner.a4` — the pitch of A. 440 unless you are playing along with something tuned differently.
- `tuner.toleranceCents` — how close counts as in tune. Default 5. A good ear stops hearing the difference around there.

### Honest limits

- **Drop B and Drop A** put the lowest strings around 55 to 62 Hz. Laptop microphones are weak down there. Those strings will read, but slower and jumpier than the rest.
- While the tuner is open, macOS shows its orange microphone dot. That is normal. The microphone turns off when the tuner closes.
- With Bluetooth headphones on, the tuner listens through the MacBook's microphone, so your music keeps its full quality (and the guitar is heard better than through a headset microphone).
- A slack new string far below pitch shows as "way flat" on the nearest string. It never pretends to be in tune.

---

## 8. The timer

**Status:** brain tested · in use on Adi's Mac · handing timers to the Clock app: the shortcut confirmed on Adi's Mac 6 Dec 2026, the app side not yet

**Timers run in the Mac's own Clock app (since 6 Dec 2026).** Once the two shortcuts below exist, `timer 10` and the timer face start a real Clock timer. Its countdown sits in the Mac's menu bar, where Clock's own pause and cancel work, and the Mac rings when it ends. Consigliere draws nothing beside the notch any more (that black wing used to cover other menu bar icons), and he no longer says a line at the end. `timer stop` cancels the Clock timer. Without the shortcuts, or if one fails, everything below still works as before with Consigliere's own timer.

**Making the two shortcuts (once, about two minutes).** Open the **Shortcuts** app.

1. **File → New Shortcut.** Name it exactly `Consigliere Timer` (click the name at the top).
2. In the search box on the right, find **Get Numbers from Input** and drag it in. It should read *Get numbers from Shortcut Input*.
3. Find **Start Timer** (from Clock) and drag it in under it. Click the duration, choose the **Numbers** variable, and set the unit to **seconds**.
4. **File → New Shortcut** again, named exactly `Consigliere Timer Stop`, with one action: **Cancel Timer** (from Clock). Skip this one if your Mac's Shortcuts has no Cancel Timer action (Adi's did not show one on 6 Dec 2026): cancel from the timer in the menu bar instead, and `timer stop` will remind you of that.

Consigliere notices new shortcuts within five minutes, or straight away after a restart. To test the first one without Consigliere, run `echo 30 > /tmp/t.txt && shortcuts run "Consigliere Timer" --input-path /tmp/t.txt` in Terminal. A 30-second timer should appear in the menu bar.

**Picking a length without typing it (since 10 Nov 2026).** Type just `timer` and the notch shows a new timer: the length in big numbers, **−** and **+** (a minute each, or the ↑ ↓ arrows), a row of usual lengths (1, 5, 10, 15, 25, 45, 60 minutes) and **start** (or Enter). It remembers the last length you used. `timer 20` and the other typed forms still work.

**While it runs** (only with Consigliere's own timer, when the shortcuts are not there), click the time beside the notch: a ring that drains, the time left, when it ends, and **pause / resume**, **+1 min**, **+5 min**, **cancel**.

Type `timer` and how long. The notch closes, and the time left shows beside it. When it ends, he tells you. (You asked him to, so rule 4 holds.)

| You type | You get |
|---|---|
| `timer 10` | 10 minutes. A bare number means minutes. |
| `timer 1.5` | 90 seconds |
| `timer 90s` · `timer 45 seconds` | seconds |
| `timer 25 min` · `timer 10m` | minutes |
| `timer 1h` · `timer 1h30` · `timer 1 hour 30 minutes` | hours |
| `timer 5m30` | 5 minutes 30 seconds |
| `timer 1:30` · `timer 1:30:00` | clock style |
| `10 min timer` · `set a timer for 10 minutes` | the natural way round works too |
| `countdown 5` | `countdown` is a nickname for the timer |

**Controlling it while it runs**

- **Click the time** beside the notch, or type `timer` on its own. The timer screen opens: the time left in big numbers, a bar draining in the glow colours, and three buttons: **Stop**, **+1 min**, **+5 min**.
- `timer stop`, `stop timer`, `cancel the timer`: stops it straight away.
- The menu bar gear (or right-click the notch) → **Cancel the timer** also works.
- Adding time to a timer that has just finished starts it again from now.

Shortest is one second, longest is 24 hours. There is one timer at a time. If he cannot read what you typed ("timer soon"), he says so and starts nothing.

While the screen is flipped (`one eighty`), there is no notch to sit beside, so the time is only visible on the timer screen.

---

## 9. Notes and reminders

**Status:** brain tested (reading the time out of what you typed) · working in the phone prototype · Mac app builds, never run

A thought arrives while you are in the middle of something. Type it into the notch and carry on. You never leave what you were doing.

| You type | What happens |
|---|---|
| `note buy new strings` | a new note in **Apple Notes** with that text |
| `remind me to call mom tomorrow at 5` | a reminder in **Apple Reminders**: "call mom", tomorrow 17:00 |
| `todo finish the report` | a reminder with no time, which is what a to-do is |
| `notes` or `note` on its own | a **glance** at the notes you made from the notch (below) |
| `reminders` or `reminder` on its own | a **glance** at what is coming up (below) |

Because these are Apple's own apps, everything syncs to your iPhone by itself. A reminder typed on the Mac buzzes your phone at the right time.

Before it closes, the notch shows what it understood (**call mom · Tomorrow 17:00**), so a misread never goes unnoticed.

**Times it understands**

| You say | It means |
|---|---|
| `in 20 minutes` · `in an hour` · `in half an hour` · `in 2 days` | that long from now |
| `today` · `tonight` · `tomorrow` · `day after tomorrow` | that day |
| `friday` · `on friday` · `next fri` | the coming Friday. If today is Friday, next week's. |
| `at 5pm` · `5:30 pm` · `18:30` · `at 06:15` | that time |
| `at 5` | 17:00. A bare hour from 1 to 6 means the afternoon. |
| `at 9` | 9:00 if that is still ahead today, otherwise 21:00 |
| `noon` · `midnight` · `in the morning` · `this afternoon` · `evening` | 12:00 · 0:00 · 9:00 · 15:00 · 19:00 |

- A day with no time means 9:00. `today` with no time, when 9:00 has already gone, means an hour or two from now.
- A time that has already passed today means tomorrow.
- Numbers that are not times are left alone: `watch 12 angry men`, `read chapter 5` and `buy 2 sets of strings` stay exactly as typed.

**The glance.** So nothing vanishes the moment the confirmation fades:

- `notes` shows the last six notes you made from the notch, newest first. Click one and Notes opens on that exact note. The buttons at the bottom make a **New note** or **Open Notes**.
- `reminders` shows up to six reminders that are not done yet, soonest first, from every list: ones you typed here, and ones made on your phone. **Click the circle** to tick one off (click again to undo). Click the words to open Reminders.
- The glance closes by itself after ten seconds, or press Escape.

Consigliere keeps its own short list of what you captured in `~/.consigliere/captures.json` (the last 50). The notes and reminders themselves live in Apple's apps, as always.

**The calendar.** `event dentist friday 3pm` puts an hour-long event in the Mac's **Calendar** with an alert ten minutes before (at the start, if it begins within 15 minutes). `event` on its own (or `agenda`) shows the next six things on your calendar, over the coming week. Click one, or the button, to open Calendar. An event must have a time: `event dentist` is refused ("When?") rather than guessed, because a wrong appointment in a real calendar is worse than a wrong reminder. Times are read exactly as reminders are (the table above).

*How it reaches Google Calendar.* Consigliere does not talk to Google. It uses Apple's EventKit to read and write the Mac's Calendar, and Calendar syncs with Google. Set it up once:

1. **System Settings, Internet Accounts, Google**: add your account and switch **Calendars** on.
2. **Calendar, Settings, General, Default Calendar**: pick your Google calendar. Events typed in the notch go to the default one.
3. The first `event` makes macOS ask whether Consigliere may use your Calendars. Say yes.

The alerts are Calendar's own, so they come when Calendar says, and Consigliere says nothing by himself. **Status:** written 11 December 2026, never built or run (it was written without a Mac to hand); see `BLIND_SPOTS.md` B13a. Not done on purpose: jobs do not write themselves into the calendar and calendar events do not become jobs. That is in the parked list.

**Not yet:** calendar dates like "25 September" or "the 3rd". Say `in 4 days`, or open Reminders and set it there.

The first time, macOS will ask whether Consigliere may add to your Reminders and control Notes. Say yes once.

---

## 9½. Flipping the screen

**Status:** works on Adi's Mac, including with an HDMI screen connected (confirmed 9 Oct 2026) · uses a private part of macOS (see below)

Type `one eighty` (or `180`, `flip`, `rotate`, `upside down`). The screen turns upside down. Type it again to turn it back. You can also hold the talk key and say "one eighty".

It turns the laptop's own screen whenever the lid is open, even with an HDMI screen plugged in; with the lid closed it turns the external screen. There is no "are you sure?" step: if you did not mean it, say it again.

**With an HDMI screen plugged in.** There are several ways to ask macOS to rotate a screen, and one that works with the laptop alone can be quietly ignored once a second screen is connected. So Consigliere asks one way, watches whether the screen actually turned, and if not, asks the next way, up to three. It can take a second or two longer than usual. Only then does he speak. If you are *mirroring* (the same picture on both screens), macOS treats the pair as one screen; Consigliere tries that too, and if macOS still refuses he tells you to switch the HDMI screen to **Extended display** in System Settings → Displays.

If it ever fails, the notch says why, and the full story of the last attempt is in `~/.consigliere/flip.log`. To see it, paste this into Terminal on its own:

```
cat ~/.consigliere/flip.log
```

**How it works, and the catch.** macOS has no public way to rotate a screen. System Settings uses a private part of macOS (a framework called MonitorPanel), and Consigliere calls the same thing, the same way the open-source app Rotator does. Private means Apple can change it in any update: if `one eighty` stops working after a macOS update, that is why, and `App/Consigliere/ScreenRotator.swift` is the file to fix. If it fails, he tells you in the notch what went wrong.

While the screen is upside down the notch is at the bottom, so Consigliere appears as a small floating pill at the top of the laptop screen instead (it stays on the laptop even with an HDMI screen connected), and dragging onto the notch and clicking it do not work until you flip back. Everything you type still works, including `bored`.

---

## 10. Ask

**Status:** brain tested (recognising a question, what gets sent, splitting the answer) · on the Mac, answered by Ollama's cloud since 24 Nov 2026: builds, not yet tried with a real Ollama key · needs an Ollama API key (Claude answered it until then, confirmed working 15 Nov 2026)

The box works like a browser's address bar. Type a name and it opens the thing. Type a question and it gets asked. There is nothing to switch and no command to learn.

**What counts as a question**

| You type | What happens |
|---|---|
| `how do i undo a git commit?` | asked. A question mark at the start or the end always means ask. |
| `what is a closure` · `why is my build failing` · `explain this` | asked. It starts with a question word. |
| `capital of italy` | asked. Several words that match nothing you have are treated as a question, but because he is less sure, he shows **Ask: capital of italy** and waits for Enter even when you spoke it. |
| `g how to tune a guitar` | **not** asked. Naming a site first still searches that site. |
| `what's app` | **not** asked. An exact name always wins. |

Before you press Enter, the row under the box says **Ask: …**, so you always know what Enter will do.

**The answer** appears in the notch as it is written: at most three short sentences, plain English. If the best answer is a command, it sits on its own line with a **Copy** button. The notch stays open until you dismiss it.

**"This" means what you copied.** Ask `explain this` or `what does this mean` and whatever you last copied (an error message, a line of code) is sent along. If your question does not say *this* or *these*, your clipboard is never sent.

**What it knows and does not know.** It answers from what the model already knows. It is very good at "how do I", "what is", "what does this error mean". It **cannot look things up**, so it does not know today's score, this week's news or current prices, and it is told to say so rather than guess. It can also simply be wrong, and a three-sentence answer has no sources. For anything that matters, check.

Looking things up live is possible later (Ollama's cloud has a web search API). It takes several seconds, so it is not in the first version.

**Who answers, and what it costs.** Since 24 November 2026 the answers come from **Ollama's cloud** (ollama.com), not Claude: Adi asked, to stop paying per question and to learn something new. Nothing runs on the Mac; the Ollama app is not used, so it takes no memory. Ollama's cloud has a free tier with usage limits, and paid plans by the month; when the free use runs out, the notch shows Ollama's own message ("Ollama said no: …"). Settings, under `ask` in the config (or settings → *Ask*):

- `model` — which model answers, default `gemma4:31b`. Any name from `curl https://ollama.com/api/tags` works (for example `gpt-oss:120b`, `kimi-k3`, `deepseek-v4.1-flash`), written **without** the `:cloud` ending the Ollama app uses. A config that still names a Claude model moves to the default by itself.
- `effort` — for models that think before answering (`gpt-oss`): `low`, `medium` or `high`. Empty by default, which leaves it out.
- `maxTokens` — the longest reply allowed, thinking included.
- `inputUSDPerMillionTokens`, `outputUSDPerMillionTokens` — 0, because Ollama is not paid per token. Only set them to keep a count.
- `monthlyBudgetUSD` — a ceiling per month, shared with smart jobs (section 20). With the prices at 0 it never fills.

The API key is stored in the Mac's Keychain, never in the config file. Questions are sent to Ollama and nowhere else. A question is only sent when you press Enter on an **Ask** row. The one other thing ever sent is a new job's title for smart jobs (section 20), which you can turn off.

**Connecting your key.** Sign in at ollama.com, then *Settings → Keys* (ollama.com/settings/keys) → *Add API key*. Click the gear (or type `settings`), open *Ask*, paste it into *Ollama API key*, and close the window. It goes into the Keychain. Ask `capital of italy` to check it works.

**In the phone prototype** the same feature runs through your Claude account instead of an API key, so the first question asks your permission, and it may be a little slower than the Mac will be.

---

## 11. The voice

**Status:** brain tested (which line, how often, no repeats) · Mac app builds, never run

### What he says

Lines live in one file, `lines.json`. Each belongs to a category: opening a site, opening an app, saved, pulled, another, empty stash, unknown, timer done, all strings in tune, and so on.

Some things have their own lines. Open YouTube and you usually get a YouTube line; otherwise a general one. He never repeats any of the last five lines he used in a category.

**The rules every line follows:** eight words or fewer. About the task or about you, never about Italians. Never advice, never a question, never a comment on how long you have been doing something.

You can add, cut or rewrite lines by editing the file. Nothing else needs to change.

### How he sounds

Day one: a macOS **Italian** system voice reading the English text, which gives a thick accent for free. Better Italian voices can be downloaded in System Settings → Accessibility → Spoken Content.

Later, if you want: pre-made audio clips from a voice service. If a clip exists for a line, he plays it; otherwise he falls back to the system voice.

### How often

The text line **always** shows. Whether it is also *spoken* is a dial:

- `theme.voice.frequency` — 0 is never, 1 is every time. Default 0.6. The variety and this dial are what keep him funny after the hundredth time.
- `speak` — the master switch.
- **Mute** — the gear icon in the menu bar, or right-click the notch. For class and the office.

---

## 12. Sounds and touch

**Status:** sounds made and playing in the phone prototype · the map of which sound goes with what is tested · Mac app builds, never run

Eight small sounds, all soft and glassy, none longer than a second. They are generated, not downloaded: the script that makes them is `scripts/make_sounds.py`, so any of them can be reshaped.

| Sound | When |
|---|---|
| open | the notch opens for typing |
| close | you dismiss it yourself. When it closes by itself after a line, it stays silent. |
| save | something goes into the stash, a note or reminder is made, a bookmark moves |
| pull | he hands something back, or you ask for another |
| nope | he does not know what you typed |
| answer | an answer has finished arriving |
| lock | a string comes into tune |
| done | the timer ends, or every string is in tune |

Opening a site or an app makes no sound. The thing appearing is the feedback.

**Touch:** the Mac's trackpad gives a small tap on open, on save, when a string locks and when the timer ends. You only feel it while a finger is resting on the trackpad, and it cannot be previewed on a phone.

Settings, under `feedback` in the config: `sounds` (on or off), `volume` (0 to 1), `haptics` (on or off). Muting the voice does not mute these, and the other way round.

---

## 13. Adding your own things

**Status:** brain tested · settings window in use on Adi's Mac

**The window (redesigned 9 December 2026).** Dark, in the notch's colours, with pages down the side: **General** (the shortcuts and whether they are listening, his voice on or off, the browser, text replacement), **Things**, **Music**, **Jobs**, **Voice and sound**, **Ask**, and **Advanced** (hotkeys, the character's files, the menu bar icon, the config file). Settings you change rarely are folded under a grey **›** line on their page. Every change saves itself half a second later (the word *saved* flashes under the name), so there is no Save button. The icon is new too: the notch as a fedora, with two eyes in its shadow (`assets/logo.svg`).

Everything he can open is an **entry**. You add entries in the settings window, so you never have to touch a file. Open it with one click on the **gear** (top right of the open notch, or the gear icon in the menu bar), with **⌘,** while the notch is open, or by typing `settings`.

An entry has:

| Field | Meaning | Example |
|---|---|---|
| Name | what you type | `bat` |
| Other names | nicknames that also work | `batman` |
| Shown as | how it looks on screen | `Absolute Batman` |
| Opens | a web page, an app, or a folder | the chapter page |
| Brave profile | for web pages, only while they open in Brave | `personal` |
| Search address | optional; makes `name words` search the site | `https://site/search?q={q}` |
| Remember where I left off | makes it a living bookmark (section 6) | on |

**Add the page I'm on** fills in the address from the tab you are looking at. You only type the name. That is how `bleach` becomes "open Bleach on Netflix" in five seconds.

**Apps.** You do not need an entry for an app at all: every app installed on this Mac (in Applications, Utilities, Apple's own apps, and `~/Applications`) opens by typing its name. `prime` finds Prime Video, `calc` finds Calculator. Your own entries always come first, and the things you open most rise to the top. To switch this off, untick **Every app on this Mac opens by name too** in settings.

Make an entry for an app when you want a nickname (`wa` for WhatsApp) or to fix which app a name opens. **Add an app** opens the usual file picker on your Applications folder: pick the app and Consigliere fills in everything, icon included. On an existing app entry, **Choose app…** swaps the app. You never need to know a "bundle identifier" again; if one in the config is wrong, Consigliere still finds the app by its name.

If a new name is exactly the same as one you already have, it warns you.

---

## 14. Look and feel

**Status:** chosen 25 September 2026 · builds · the phone prototype still shows the older Aurora look

The look is **Nocturne, liner notes**: the back of a CD booklet, at night. It was drawn from Adi's own desktop (the dark blue Deftones wallpaper with its beam of light), then stripped of anything cute.

- **The notch** stays black like the hardware. Along its bottom edge runs one thin line of steel-blue light, and a little film grain sits on its surface. A faint cold light surrounds it while it is open.
- **Type.** What matters is in thin Helvetica Neue, large, lowercase. Everything else (hints, where a thing opens, the tuning, "cents · tune up") is in small monospaced type, IBM Plex Mono, which ships inside the app.
- **Lists** read like a track list: `01 youtube ········ brave / personal`. The highlighted row gets a hairline of steel on its left edge, not a filled box. Rows are separated by hairlines.
- **His line** appears quietly after a dash, lowercase, in steel: `— it's done. don't ask how.`
- **The tuner** shows the note huge and thin; the needle is a short steel bar that turns white when the string is in tune. Strings already in tune turn steel.
- **The timer** is a big thin countdown over a thin steel bar.
- **Buttons** are outlines with a small monospaced label. There are no coloured fills anywhere.
- **One accent colour.** Everything that is not ink is the same steel blue.

What you can change without touching code, under `theme.look` in the config:

| Key | Default | What it does |
|---|---|---|
| `accent` | `#A9BBD6` (steel) | the one accent colour: the row marker, his line, the needle, the rim of light |
| `glowColors` | `#7890C8`, `#16233C`, `#0B1222` | the faint light around the open notch, inner to outer |
| `glowStrength` | `0.35` | 0 turns that light off |
| `grain` | `0.06` | how visible the film grain is; 0 turns it off |
| `textSize`, `caretBlinkMs` | `19`, `600` | base text size; cursor pulse |

The motion (`theme.motion.stiffness` and `damping`) is unchanged: the same spring as before.

A config written before this look (it has no `accent`) moves to it automatically the first time the new version starts. Text size and motion are kept.

On a screen with no notch (an external monitor, or while the screen is flipped), it appears as a small floating pill at the top centre. The settings window stays a normal Mac window.

---

## 15. Hotkeys

**Status:** written into the app · never run · you may well change them on the Mac

**Tap shortcuts (since 10 Nov 2026).** Nothing to type out, so nothing to get wrong:

| Do this | It does |
|---|---|
| tap **Command** twice, quickly | opens the box (again to close it). It was Option until 6 December 2026, but the Claude app uses that. |
| tap **Control** twice, quickly | saves the page in front to the stash |
| hold the **right Option** key | talk; let go to run it |

**They need the Accessibility permission** (System Settings → Privacy & Security → Accessibility → Consigliere). Without it macOS hides the other keys you press, so ⌘C then ⌘V would look like tapping Command twice. Since 6 Dec 2026 the taps simply stay off until it is allowed; Settings → Hotkeys says so and has an **Allow…** button. (Before that, copy-paste kept opening the notch.) Since 9 Dec 2026 they start working the moment you allow it, with no restart: before, macOS had already handed Consigliere deaf listeners at launch, so the taps did nothing until it was restarted. `cat ~/.consigliere/keys.log` shows whether it is listening and each double tap it noticed (which modifier, never other keys).

A tap is the key pressed alone and let go. Using Command, Option or Control normally (⌘C, ⌥E for an accent, ⌃C, ⌘-click) never counts, because another key was pressed. Switch them off with **Tap shortcuts** in settings, or `hotkeys.gestures: false`.

**The older hotkeys still work beside them**, and are now set by pressing them: in **settings → Advanced → Hotkeys**, click one and press the keys you want. Before this they were typed as text like `ctrl+opt+s`, and one typo silently switched that hotkey off.

| Hotkey | Does | Default | Config key |
|---|---|---|---|
| Open | opens the box in the notch; press again to close it | `opt+space` (⌥Space) | `hotkeys.open` |
| Talk | hold to talk, release to run | `ctrl+opt+space` (⌃⌥Space) | `hotkeys.talk` |
| Save | saves the front browser page to the stash | `ctrl+opt+s` (⌃⌥S) | `hotkeys.save` |
| Mark my place | moves a living bookmark to the page in front | `ctrl+opt+m` (⌃⌥M) | `hotkeys.mark` |

Write them as modifiers joined by `+`, ending in a normal key: `cmd`, `opt`, `ctrl`, `shift`, then a letter, a digit, `space`, `return` and so on. **A modifier on its own cannot be a hotkey on a Mac** (so "just the right Option key" is not possible); there must be a normal key at the end.

Change them by typing `settings` in the notch → **Advanced**. They take effect half a second after you set them; there is no Save button any more.

Inside the open notch: **Enter** runs the highlighted row, **↑ ↓** move the highlight, **Escape** closes, and so does a click anywhere else.

**The menu: Settings, Mute him, Cancel the timer (when one is running), Quit.** **Right-click his head in the menu bar** (while a job is active), click the **gear icon in the menu bar** if it is switched on (Adi switched it off on 6 Dec 2026), or right-click or control-click the notch. ⌘, while the box is open goes straight to Settings. Right-clicking the notch can miss while the timer shows beside it, because the notch's own window catches the click first; the menu bar icon has no such problem. Hide the icon in settings → *Advanced* (*Icon in the menu bar*), or `menuBarIcon: false` in the config.

**The tutorial.** Three slides that cover everything: they show once the first time Consigliere starts, and after that whenever you type `help`, or click **How it works** at the bottom of the settings window's sidebar. The hotkeys on the slides are whatever yours are set to.

---

## 16. The config file, key by key

`~/.consigliere/config.json`. It is created with sensible defaults the first time the app runs. **Every key is optional**: leave one out and the default is used. If you make a typo that breaks the file, the app uses defaults for that run and **leaves your file alone**, so a mistake never wipes your settings.

```json
{
  "hotkeys": { "open": "opt+space", "talk": "ctrl+opt+space", "save": "ctrl+opt+s", "mark": "ctrl+opt+m" },
  "browser": "com.officecommun.search",
  "brave": {
    "binaryPath": "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser",
    "personalProfileDir": "Default",
    "workProfileDir": "Profile 1"
  },
  "speak": true,
  "speechLocale": "en-IN",
  "theme": {
    "motion": { "stiffness": 260, "damping": 24 },
    "look":   { "palette": "nocturne", "accent": "#A9BBD6", "glowColors": ["#7890C8", "#16233C", "#0B1222"], "glowStrength": 0.35, "grain": 0.06, "textSize": 19, "caretBlinkMs": 600 },
    "voice":  { "voiceName": "", "rate": 0.95, "pitch": 0.9, "frequency": 0.6 }
  },
  "tuner": { "a4": 440, "toleranceCents": 5, "lastTuningID": "guitar-standard", "customTunings": [] },
  "ask":   { "model": "gemma4:31b", "effort": "", "maxTokens": 1024, "monthlyBudgetUSD": 2 },
  "feedback": { "sounds": true, "volume": 0.5, "haptics": true },
  "includeInstalledApps": true,
  "jobs": { "dayStart": "09:00", "bedtime": "00:30", "cooldownMinutes": 45, "laterMinutes": 30, "maxLevel": 3, "roamMinutes": 3, "openListAt": "10:00", "bindings": {} },
  "character": { "folder": "~/.consigliere/character", "size": 64, "roam": false, "facesLeft": false },
  "music": { "player": "spotify" },
  "catalog": [ ]
}
```

| Key | Meaning |
|---|---|
| `hotkeys.*` | see section 15 |
| `browser` | the bundle identifier of the browser web pages open in. `com.officecommun.search` (Search, the default) or `com.brave.Browser`. |
| `brave.binaryPath` | only used while `browser` is Brave. Where Brave lives. Only change it if you installed Brave somewhere unusual. |
| `brave.personalProfileDir`, `brave.workProfileDir` | the folder names Brave uses for your two profiles. Found on day one. |
| `speak` | master switch for the voice |
| `speechLocale` | the accent the Mac should expect when you talk to it. `en-IN` is English as spoken in India; try `en-US` or `en-GB` if it mishears you. |
| `theme.motion.stiffness` | how hard the notch snaps open. Higher is snappier. |
| `theme.motion.damping` | how quickly it settles. Lower is bouncier. |
| `theme.look.accent` | the one accent colour (section 14) |
| `theme.look.glowColors` | the three colours of the faint light around the open notch, `#RRGGBB`, inner to outer. An unreadable one falls back to the default. |
| `theme.look.grain` | film grain on the notch, 0 to 1 |
| `theme.look.glowStrength` | 0 is no glow, 1 is full |
| `theme.look.textSize`, `caretBlinkMs` | base text size in points; how long one cursor pulse takes |
| `theme.voice.voiceName` | which system voice. Empty means the best Italian one installed. |
| `theme.voice.rate`, `pitch` | 1.0 is the voice's normal speed and pitch |
| `theme.voice.frequency` | 0 to 1, how often lines are spoken as well as shown |
| `tuner.*` | see section 7 |
| `ask.*` | see section 10 |
| `feedback.*` | see section 12 |
| `includeInstalledApps` | every installed app opens by name without an entry (section 13) |
| `jobs.*` | when he comes out about jobs, and what words open what (section 20) |
| `character.*` | where his pictures are, how big he is, whether he may fly out (section 21) |
| `music.player` | `spotify` or `music` (Apple Music) (section 23) |
| `catalog` | your entries (section 13). One entry looks like this: |

```json
{ "name": "bat", "display": "Absolute Batman", "aliases": ["batman"], "kind": "site",
  "target": "https://…", "profile": "personal", "living": true }
```

`kind` is `site`, `app`, `path` or `tool`. For an app, `target` is its bundle identifier (for example `com.valvesoftware.steam`). For a folder, it is the path (`~/Downloads`). `tool` is for built-in things: `tuner`, `timer`, `note`, `reminder`, `event`, `flip`, `help`, `pull` (what `bored` runs), `settings`, `jobs`, `done`, `diary`, `quiet`, `music`, `playpause`, `next`, `louder`, `quieter` and `volume`.

---

## 17. Where your files live

| File | What it holds |
|---|---|
| `~/.consigliere/config.json` | every setting and every entry |
| `~/.consigliere/usage.json` | how often you open each thing, for tie-breaking |
| `~/.consigliere/line-state.json` | which lines he used recently, so he does not repeat |
| `~/.consigliere/captures.json` | the last 50 notes and reminders made from the notch, for the glance |
| `~/.consigliere/jobs.json` | today's jobs: what is done, skipped, still owed, and when he last came out |
| `~/.consigliere/character/` | your own pictures for the character, if you have any (section 21) |
| iCloud Drive `/Consigliere/stash.json` | the stash. If iCloud Drive is off, it lives in `~/.consigliere/` instead. |
| iCloud Drive `/Shortcuts/Consigliere/` | the three small text files the iPhone shortcuts and the Mac pass back and forth (`docs/IPHONE.md`) |

All plain text. You can open, read and back up any of them. If the stash file is ever damaged (a half-finished sync, say), the app moves it aside under a new name and starts a fresh one. **It never deletes it.**

---

## 18. When something goes wrong

This section will grow once the app has actually run. What can already be predicted:

| Problem | Likely cause | Fix |
|---|---|---|
| A site opens in Brave, not Search | `browser` in the config says Brave | Settings → General → Open web pages in → Search |
| A site opens in the wrong Brave profile (Brave only) | the profile folder names in the config are wrong | find the real names (DAY_ONE.md) and set `brave.personalProfileDir` / `workProfileDir` |
| Hold-to-talk does nothing | microphone or speech permission was refused | System Settings → Privacy & Security → Microphone, and Speech Recognition |
| Music in Bluetooth headphones turns muffled while Consigliere listens | it is using the headphone microphone (it should pick the MacBook's) | see BLIND_SPOTS B17a; meanwhile set System Settings → Sound → Input to MacBook Pro Microphone |
| Save hotkey does nothing | macOS blocked Consigliere from asking the browser for its tab | System Settings → Privacy & Security → Automation → allow Consigliere to control Search (or Brave) |
| The voice is not Italian | no Italian voice installed | System Settings → Accessibility → Spoken Content → System Voice → Manage Voices → Italian |
| Settings seem ignored after you edited the file | a typo broke the file, so defaults are in use | fix the typo. Your file was not touched. |
| The tuner is jumpy on the lowest string in Drop B or Drop A | laptop microphones are weak at those pitches | pluck closer to the laptop, or tune that string by ear from the one above |

---

## 19. What is built and what is not

| Piece | State |
|---|---|
| Matcher, stash, line picker, tuner maths, timer, living bookmarks, iPhone sync, reading reminders, asking | **Built and tested in JavaScript** (36 tests) |
| The same, in Swift | **Compiles and passes all 41 tests on GitHub's cloud Mac** |
| Phone prototype (notch feel, typing, stash, tuner, voice preview) | **Working** |
| Cloud-Mac build and test workflow | **Running on every push.** First run all green. |
| The Mac app: notch, hotkeys, opening things, drag to save, voice, sounds, settings window, tuner, timer, notes and reminders, hold-to-talk, Ask | **Runs on Adi's MacBook** (first launch 25 September 2026). Built and tested on every push by GitHub's cloud Mac. |
| Ask | **Brain built and tested; works in the phone prototype.** On the Mac it answers all at once rather than word by word. |
| Full line bank | **243 lines written**, in `defaults/lines.json`. Edit freely. |
| Saving from the iPhone, and Bored on the iPhone | **Mac-side logic built and tested.** The two shortcuts are written up step by step in `docs/IPHONE.md` and have not been built on a real phone yet. |
| The look (first) | Aurora, in the phone prototype. Replaced on the Mac by Nocturne. |
| Interface sounds | **Made** (eight WAV files, generated by a script). Playing in the phone prototype. |
| Round two (25 Sep 2026) | Timer screen with Stop and more time · glance at notes and reminders · every installed app opens by name · app picker in settings · flipping the screen · three-slide tutorial · one-command updates (`scripts/install.sh`). All build; not yet tried on the Mac. |
| The look | **Nocturne, liner notes**, chosen and built (section 14). |
| Version 2 (11 Oct 2026) | Jobs with starters, the character who flies out, the diary, music by name (sections 20 to 23). Brain built and tested in JavaScript and Swift; the app builds. **Not yet run.** |

Ideas that are parked, not planned: jobs with a time written into the Calendar as events, and calendar events offered as jobs, a calculator in the box (so sums never go to the AI), Look (drag a box on the screen and ask about it), finding saved things by meaning, a hook so your own scripts can make him announce things, cheat codes, a metronome, screenshots into the stash, running your own Shortcuts by name, a live football score in the notch, silent "idle" cards (a chord shape, a line of Python) in the closed notch.

---

## 20. Jobs

**Status:** brain tested (reading jobs, what opens each one, when he comes out, carrying jobs over) · in daily use on Adi's Mac since 12 Oct 2026

The day's to-do list, the family-business way: they are **jobs**. The thing that makes this one different from a diary is that every job knows **what to open**. You never have to go and find the book or the course: **start** opens it.

**Type `jobs`** and the checklist opens in the notch:

- **Add** by typing in the line at the bottom and pressing Enter. Commas add several at once (`read 30 min, gym, duolingo by 10pm`). The line stays ready for more.
- **Tick** a box and the job is done, with a small pixel explosion and a sound. Tick it again if you did it by mistake.
- **start** (on jobs that know what to open) opens it and starts the timer for the job's length.
- Click **⋯** at the end of a job (or right-click it) to delete it, mark it done or move it.
- **More than five jobs?** The list shows five at a time and scrolls (trackpad or mouse wheel) for the rest; the add line always stays in view. A job you add scrolls into view. (Added 15 Nov 2026, not yet confirmed on Adi's Mac.)
- **Escape**, or a click anywhere else, closes the list.

**Every day from 10:00** the list opens by itself, the first time you are at the Mac after that (not while a Focus mode with his filter is on, and not after `quiet`), so the day starts with a look at what is on the books. It opens without taking the keyboard, so nothing you are typing lands in it; click the line at the bottom to add. Untouched, it closes after a minute. Change the time with `jobs.openListAt` (empty: never).

Shortcuts from the box, if you prefer them:

| You type | What happens |
|---|---|
| `jobs read 30 min, swift course` | adds them without opening the list. He says back what he understood. |
| `done read` | that job is done. `done` on its own finishes the one you started. |
| `quiet` (or `hush`, `leave me alone`) | he stays in the notch until tomorrow |

- **Commas** separate jobs. "and" does not, so `call mom and dad` is one job.
- **How long**: `30 min`, `for an hour`, `half an hour`, `1.5h`. Starting the job starts a timer that long; when it ends he asks *done?*
- **When**: `by 10pm`, `at 6`, `in 20 minutes`: the same times reminders understand (section 9).
- Saying the same job again (`read 45 min`) updates it instead of adding a second one.

**What starts a job.** He looks for one of your things in the job's words: `read` opens Books, `duolingo` opens Duolingo, `finish the swift course` opens your entry called `swift course` (make it a living bookmark, section 6, and it opens where you stopped). If nothing fits, **start it** opens the box and asks *what opens "practice guitar"?*: whatever you open next becomes that job's starter, and the first word is remembered (`practice` → that thing) for every later job. These learned words live under `jobs.bindings` in the config.

**Folders.** The list is sorted into folders, `work` and `general` to start with. Name your own in settings → *Jobs and music* → *Folders* (commas between them), or under `jobs.groups` in the config. No code needed. Leave it empty for one plain list.

- Click a folder's header to fold or unfold it. Folded folders stay folded the next time the list opens. A folded folder with something due shows a small square and *1 due*, so nothing hides.
- Type `work: email the landlord` to put a job straight into *work*. Only a folder that exists counts, so `call at 6:30` stays as it is.
- **⋯** (or right-click) → **Move to** changes a job's folder.
- Jobs in no folder sit under **other** at the bottom.

**Smart jobs (Ollama).** When the plain rules cannot tell what opens a new job, or which folder it belongs in, he asks Ollama's cloud (Claude until 24 November 2026): `email the landlord` gets Gmail and *work*, `practice guitar` gets *general* and nothing to open. The job appears at once; the answer fills in about a second later, and only fills what is still empty. Anything you typed or picked yourself always wins. The model can only pick names that exist, so it can never invent an app. Ollama's cloud models cannot be held to an exact reply format the way Claude could, so the shape is asked for in words, and a reply wrapped in a sentence or a code fence is still read.

- It needs the Ollama API key (settings → *Ask*). Without one, everything works as before.
- What is sent: the new job's title, the *names* of your apps and saved things, and your folder names. Never addresses, notes or anything else. Jobs the plain rules already placed (`read` → Books) are never sent.
- It uses the same Ollama key and the same free allowance as Ask.
- Turn it off in settings (*Ollama picks what opens a new job*), or `jobs.smart: false`.

**Status (added 15 Nov 2026):** brain tested (folders, what is sent, how replies are checked) · Mac app builds · not yet confirmed on Adi's Mac, and never yet run against the real API.

**Owed.** A job you did not finish moves to tomorrow, owed one more day. Nothing is lost, and nothing counts a streak; it just says *owed 3 days*, and he lets you know about it.

**The day** runs from 04:00 to 04:00, so a job typed at one in the morning belongs to the evening before.

## 21. The character

**Status:** in use on Adi's Mac since 12 Oct 2026 (`pet`, the head beside the notch, a custom GIF) · head beside the notch confirmed again 4 Nov 2026, after the fly-out-setting fix · the timing of when he comes out is brain tested

**His head in the menu bar.** If there is any job not ticked off and not skipped, his head sits in the menu bar as an icon of its own, among your other menu bar apps; when there is none, he is gone. He takes his own slot, so he never covers another app's icon (until 6 Dec 2026 he sat in a black wing beside the notch, which floated over the icons underneath). **⌘-drag** him to wherever you want him in the menu bar; he remembers the spot. In the menu bar he faces the other way from the notch. Click him for the jobs list; right-click him for Settings, Mute and Quit. A job you started, put off with **later**, or that has a time later today still counts. He is checked every 30 seconds. (Before 10 Nov 2026 he could vanish after a sleep or a screen change and stay gone.)

He lives in the notch: he sits beside his lines when the notch opens. **He does not come out about jobs** (Adi turned that off on 13 October 2026: it was annoying). A waiting job shows his head in the menu bar, always, whatever the fly-out switch says (since 29 October 2026; before that a stray fly-out setting could hide the head completely). Click the head for the list. If he is ever missing while a job is due, `cat ~/.consigliere/notch.log` shows which build is running and what it decided. If `character.roam` is switched back on, he also flies out silently when a job is due, and a click opens a card with **start it · later · skip today**; while he is out, the head is not shown.

- **He gets bolder when ignored.** If nobody clicks him for three minutes he flies home, and next time he comes out bolder: first he bobs under the notch, then drifts along the top, then wanders the upper third bigger, then loops round the middle of the screen twice the size. Any click resets him.
- **He never speaks first.** The voice only comes once you click.
- **He leaves you alone** before `jobs.dayStart` (09:00), when nobody has touched the Mac for five minutes, for 45 minutes after each visit (10 for jobs with a time), during `quiet`, and in Focus modes you choose:
  **System Settings → Focus → (say, Study) → Focus filters → Add filter → Consigliere → switch on "Stay in the notch".** In those Focus modes only his head shows, in the menu bar; click it for the list.
- **Bedtime.** After `jobs.bedtime` (00:30) he comes out about one job only: bed. **going** closes the books (section 22) and he stops; **10 more** gives you ten minutes.
- **Mouse clicks go through.** He is in a window exactly his size, so a click anywhere else lands on whatever is underneath.

**Playing with him.** Type `pet` (or `dragonite`, `come here`, or click him at the top of the jobs list) and he flies out of the notch to wander around the screen. Then:

| You | He |
|---|---|
| rub the mouse over him | pixel hearts float up, he wiggles, and now and then says something (in a speech bubble, and out loud) |
| click him | hops, one heart |
| drag him and let go fast | gets thrown: tumbles, bounces off the edges of the screen, sees stars, rights himself, grumbles |
| right-click → **Follow me** | chases your cursor for twenty seconds |
| right-click → **Fetch**, then click anywhere | flies to where you clicked (the click also lands on whatever is there) |
| right-click → **Go home**, or type `go home` (`go back`, `go away`, `back off`, `scram`, `bye`) | says goodbye and flies back into the notch |

He never lingers: left alone for 12 seconds he flies home by himself, and after 45 seconds out he goes home whatever he is doing. Typing `pet` while he is out brings him over to the cursor. `go home` works when he is out about a job too: it means "not now", like closing his card, and does not count as ignoring him. He talks only right after something you did to him. You can drag and pet him when he is out about a job too; a click then opens the job card as usual.

**Your own character.** Put pictures in `~/.consigliere/character/`: an **animated GIF** called `idle.gif` (plus `fly.gif` if flying should look different), or numbered PNGs `idle_0.png`, `idle_1.png`… and `fly_0.png`…. Any one GIF, or any PNGs, in the folder also work. A GIF plays at its own speed. Most game sprites face left: tick **The pictures face left** in settings (`character.facesLeft`) so he turns the right way when he flies. Pixel art stays sharp. Press **Save** in settings (or restart) to load them.

On Adi's Mac the folder holds **Gengar in a mafia fedora**: Gengar's animated sprite from Pokémon Black and White (Pokémon Showdown's sprite collection, `play.pokemonshowdown.com/sprites/gen5ani/gengar.gif`), with a pixel fedora put on every frame by `scripts/hat.py`:

```
python3 scripts/hat.py gengar.gif ~/.consigliere/character/idle.gif
```

The script finds the top of his head in each frame, so the hat follows him as he moves; it works on other characters too (tweak `SINK` if it sits too high or low). Dragonite, the one before, is kept in `~/.consigliere/characters-retired/`. Without a folder he is the little orange dragon that ships with the app. Art that belongs to someone else (a Dragonite) stays in that folder and never goes into the repo.

Settings: **settings → Jobs and music**, or `character.size`, `character.roam` (off, the default: he never leaves the notch for a job; a waiting job only shows his head), `jobs.maxLevel` (0 to 3: how bold he may get), `jobs.roamMinutes`.

## 22. The diary

**Status:** Mac app builds, never run

- `diary long day, good one` adds a line, with the time, to **one Apple Notes note per day** ("Consigliere diary · 11 Oct 2026").
- `diary` on its own opens today's.
- When you tell him **going** at bedtime, the day's jobs (done, skipped, still owed) are written into the same note. That is the whole record: no charts.

## 23. Music

**Status:** `play …` works on Adi's Mac with Spotify (11 Oct 2026) · the player in the notch (9 Dec 2026) tested on his Mac with his account: his playlists, covers and songs show, and a song pressed started playing in 0.02 s; not yet used by him day to day · the click-wheel look seen on screen, not yet used · Apple Music not yet tried · lyrics (11 Dec 2026): the reading and choosing are tested and LRCLIB's answers checked by hand; the build compiles, not yet seen on his Mac

### The player in the notch

Your Spotify, inside the notch, without ever opening Spotify. Spotify itself runs hidden in the background. (It replaced the floating iPod of 6 December, which was too big, would not close, and whose wheel did not work.)

**Open it:** type `music` (or `ipod`) in the box · tap **Shift twice** · right-click Gengar → **Music** · while music plays, click the little cover beside the notch. **Esc**, a click anywhere else, or the same again closes it; the music carries on.

It has two looks; **settings → Music → "music" and ⇧ ⇧ open** chooses which one opens:

**The player** (the usual one; made narrow on 9 December 2026). It opens on **what is playing and nothing else**, straight under the notch: the cover, the song, ♥, a progress bar you can click to jump, and ⏮ ▶︎ ⏭. Under the buttons, one row of six: **Recent, Playlists, Liked, Albums, Artists, Search**. Pressing one turns the same panel into that list; the row at the top (‹, the little cover, the song) takes you back. The cover is as large as the screen allows: the notch window can only be half the screen tall.

| Do this | It does |
|---|---|
| Return · Space (on what is playing) | play or pause |
| ← → (on what is playing) | previous, next song |
| ↓ (on what is playing) | opens Recent |
| click a song · ↑ ↓ then Return | plays it, carrying on in its playlist, album or Liked Songs |
| click a playlist, album or artist | goes inside; the top row or ← goes back out, and ← again back to what is playing |
| **Search**, then type | your own playlists, artists and songs at once; Spotify's search fills in under them a moment later |
| ♥ | adds the song to Liked Songs, or takes it out |

**Albums** are the albums of songs you have liked or played lately, A to Z.

**Lyrics.** The speech-bubble button beside ♥ (or **L**) swaps the cover for the song's words, over a dark blur of the cover. Timed lyrics scroll by themselves and light up the line being sung; click a line to jump there. Some songs only have the words without times: those show as a page you scroll, marked *Not timed for this song*. Some have none ("No lyrics for this one"), especially obscure songs and remixes. Press the button again for the cover. It stays the way you left it next time the player opens.

Where the words come from: **LRCLIB** (lrclib.net), a free, open lyrics database with no account and no key. Spotify's own lyrics are not used: apps can only reach them with your browser's login cookie, which breaks often and is against Spotify's rules. **What is sent:** the song's title, artist, album and length, over HTTPS, and only while the lyrics are showing. Nothing about you, no Spotify login, no cookies. Each song's words are then kept in `~/.consigliere/lyrics/` (one small file per song), so a song is only ever looked up once; "none found" is asked again after a week. Switch it all off with **settings → Music → Lyrics in the player** (`music.lyrics`): the button goes and nothing is ever sent.

**Spotify stays out of sight.** It is started hidden. Spotify likes to show its window while it loads, so for 20 seconds after Consigliere starts it, any time it appears it is hidden again; after that, clicking it in the Dock opens it normally. `play …` no longer falls back to opening Spotify's search page when nothing matches; the notch says "Couldn't find … on Spotify" instead.

**The click-wheel player.** A small white player that hangs out of the notch, with menus like the classic ones. `ipod` always opens this one.

| Do this | It does |
|---|---|
| drag around the wheel · two-finger scroll over the player · ↑ ↓ | moves through a list, with a click |
| the middle button · Return · Space | opens, or plays what is highlighted |
| **MENU** (top of the wheel) · ← · Delete | back one screen; on the main menu, closes it |
| ⏮ ⏭ ▶︎❙❙ on the wheel · → | previous, next, play or pause |
| on **Now Playing**: the wheel | volume |
| on **Now Playing**: the middle button, then the wheel | moves through the song; it jumps there when the wheel rests |

The main menu: **Now Playing, Recently Played, Playlists, Liked Songs, Artists, Shuffle Songs.** Inside a playlist or album, the first row is **Shuffle**.

**Beside the closed notch,** while music plays: the song's cover on the left and small moving bars on the right. The bars move with the song: Consigliere listens to Spotify's sound (only Spotify, only while they show) and turns it into four loudness numbers, bass on the left to treble on the right; nothing is recorded or kept. macOS asks once to let it "record audio from other apps"; say no and the bars keep a made-up movement. When you pause, they sink and fade for about a second before the black shrinks back. Click either to open the player. Switch it off in settings (*While music plays, show the cover and bars beside the notch*, or `music.showBesideNotch`).

**Why it is fast:** Spotify is started hidden a few seconds after Consigliere starts (*Start Spotify hidden with Consigliere* in settings, or `music.startSpotifyHidden`). Your library is kept in `~/.consigliere/spotify-library.json` and refreshed in the background (at launch, every 15 minutes, and when the player opens if it is more than two minutes old), and the top covers are fetched at launch, so the player opens instantly. Playing goes straight to the Spotify app for everything (a song in its playlist, album or Liked Songs, or a whole playlist, album or artist): measured on 9 Dec 2026, about 0.3 seconds with no internet involved. Spotify's Web API is only the fallback. Spotify announces every song change, so Now Playing follows along by itself.

**One limit:** Spotify does not let apps read its own made-for-you mixes (Discover Weekly, Daily Mix) song by song. They can be played, not browsed.

### Logging in (once)

1. On **developer.spotify.com → Dashboard → your app → Settings → Redirect URIs**, add `http://127.0.0.1:8973/callback` and save.
2. Make sure the **Client ID** is in **settings → Jobs and music** (press Save).
3. **Log in…** there, or **Log in to Spotify** in the player. Spotify's own page opens in the browser; say yes. The tab then says *Consigliere is connected to Spotify*.

No password passes through Consigliere. What it keeps is a "refresh token", in the Keychain, never in a file. **Log out** forgets it and the saved library.

### From the box

| You say or type | What happens |
|---|---|
| `play slipknot` · `music deftones` · `play gym heavy` | plays it |
| `pause` (or `resume`) | pauses or carries on |
| `next` · `skip` | next song |
| `louder` · `quieter` · `volume up` | the Mac's volume, by a tenth |
| `volume 30` | the Mac's volume, out of 100 |

Since 6 Dec 2026, `play …` first takes off the words that only say how ("on spotify", "the song", "by"), then looks in **your own** playlists, artists, albums and songs (so `play gym heavy` finds your playlist), and only then searches Spotify, playing a result only if its name really matches. Before, `play slipknot on spotify` searched for those exact words and played someone else, after a long wait for Spotify to start. `play me some youtube` still opens YouTube.

Not logged in, it still works the older way with the Client ID and secret: it searches and plays the best song.

**Apple Music**: set **Music plays in** to Apple Music. It searches your library and plays the first match. No key needed; the notch player is for Spotify only.

The first time, macOS asks whether Consigliere may control Spotify (or Music). Say yes once. Consigliere asks a few seconds after it starts, not in the middle of playing something. If you said no, the player says so: **System Settings → Privacy & Security → Automation → Consigliere → Spotify**.

**If it does not play**, the player says why, and `cat ~/.consigliere/music.log` shows every step: each song played from the player with how long Spotify took, any refusal, and the last `play …` (never a key or token).

---

## 24. Text replacement in Brave

**Status:** brain tested (when to replace, what to delete, what to type) · works on Adi's Mac in Brave (4 Nov 2026)

The shortcuts you keep in **System Settings → Keyboard → Text Replacements** (`omw` → *On my way!*) work in Safari and Apple's apps, but not in Brave: Chromium browsers handle typing in web pages themselves and skip macOS's text system. Consigliere fills the gap. Type a shortcut in Brave, then a space or punctuation, and it is replaced, the same as everywhere else.

- **The list is the one you already have.** Add, change or delete shortcuts in System Settings as usual; Consigliere reads them again within 30 seconds of switching apps. To add shortcuts only for Brave, put them under `textReplacement.extra` in the config: `[{ "shortcut": "addr", "phrase": "Bengaluru" }]`. Those win when a shortcut is in both.
- **When it fires:** a shortcut at the start of a word, followed by a space or `. , ! ? ; : )`. The space or punctuation is kept. Case does not matter (`OMW` works). `now` never fires inside `known`.
- **Only in Brave**, including Brave web apps. Other apps already have macOS's own, and so does **Search**: it runs on WebKit, as Safari does, so your Text Replacements work there with no help (Search's Edit › Substitutions › Text Replacement, on when the Mac's own setting is). Never add Search to this list, or each shortcut would be replaced twice. Shortcuts under `textReplacement.extra` work only in Brave. The list of apps is `textReplacement.apps`; switch it all off with `textReplacement.on: false`.
- **Permission, once:** macOS asks to let Consigliere control the computer. Say yes, or turn it on in **System Settings → Privacy & Security → Accessibility → Consigliere**. It starts working within two seconds of the switch going on, no restart needed.

**What it can see.** To notice a shortcut it has to follow the keys typed while Brave is in front. It keeps only the last few characters, in memory, and forgets them on any click, arrow key, ⌘ shortcut or app switch. Nothing typed is ever saved or sent anywhere, and macOS keeps password fields away from it entirely. `~/.consigliere/text-replacement.log` says whether it is on, whether the permission is there, and how many shortcuts it found: never what was typed.

**If nothing happens**, `cat ~/.consigliere/text-replacement.log`. "waiting for the Accessibility permission" means the switch above is off. "System Settings: 0" means macOS would not let it read your list; add them under `textReplacement.extra` instead.

---

## Updating to a new version

When new code is ready, one command does everything: gets it, builds it, signs it, replaces the app in Applications and starts it. New built-in commands (like `flip`, `settings`, `help` and `bored`, all added after the first release) are added to your config automatically the next time Consigliere starts after an update. If you had deliberately deleted one of them in Settings, it stays deleted; only genuinely new commands get added.

```
~/Code/consigliere/scripts/install.sh
```

The first time takes a few minutes; after that about a minute. If you added your Apple ID in Xcode (Settings → Accounts), the app is signed the same way every time and macOS keeps its permissions between updates. Without it, macOS may ask for the microphone and the other permissions again after an update.
