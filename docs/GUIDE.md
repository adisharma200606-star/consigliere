# Consigliere — the guide

Everything Consigliere does, how to use it, and how to change it. Written for you, not for programmers.

Each section starts with a **Status** line, so you know how sure each part is:

- **Tested** means the logic is covered by automated tests (in JavaScript in `reference-js/`, and again in Swift).
- **Confirmed** means it has been used on a real Mac and works.
- **Not yet confirmed** means it builds and its logic is tested, but nobody has checked it on a Mac yet. Expect surprises.

If the guide and the app ever disagree, that is a bug in one of them. Please report it. Why things are the way they are, with dates, is in [`DECISIONS.md`](DECISIONS.md). What leaves your Mac is in [`PRIVACY.md`](../PRIVACY.md).

---

## Contents

1. [What it is](#1-what-it-is)
2. [Opening things](#2-opening-things)
3. [Talking instead of typing](#3-talking-instead-of-typing)
4. [Saving things (the stash)](#4-saving-things-the-stash)
5. [Getting things back](#5-getting-things-back)
6. [Bookmarks that remember where you stopped](#6-bookmarks-that-remember-where-you-stopped)
7. [The timer](#7-the-timer)
8. [Notes and reminders](#8-notes-and-reminders)
9. [Flipping the screen](#9-flipping-the-screen)
10. [Ask](#10-ask)
11. [The voice](#11-the-voice)
12. [Sounds and touch](#12-sounds-and-touch)
13. [Adding your own things](#13-adding-your-own-things)
14. [Look and feel](#14-look-and-feel)
15. [Hotkeys](#15-hotkeys)
16. [The config file, key by key](#16-the-config-file-key-by-key)
17. [Where your files live](#17-where-your-files-live)
18. [When something goes wrong](#18-when-something-goes-wrong)
19. [What is confirmed and what is not](#19-what-is-confirmed-and-what-is-not)
20. [Jobs](#20-jobs)
21. [The character](#21-the-character)
22. [The diary](#22-the-diary)
23. [Music](#23-music)

[Updating to a new version](#updating-to-a-new-version) · [Ideas that are parked](#ideas-that-are-parked)

---

## 1. What it is

Consigliere lives in the notch at the top of your MacBook screen. Most of the time you cannot see it. You call it, it does one thing fast, an Italian voice says a short line, and it disappears.

It follows five rules. They explain most of the choices below.

1. **The action comes first, the voice after.** He never makes you wait for a joke.
2. **Fast.** Under a second and a half from Enter to the thing being open.
3. **Nothing to memorise.** You type the *name* of what you want. There are no commands.
4. **He never speaks first.** He only talks in reply to something you just did, or something you asked him to tell you (like a timer ending). He never leaves the notch on his own: only `pet` brings him out, and not for long (section 21).
5. **One little character, and nothing that watches you.** No streaks, no dashboards, no watching your screen.

---

## 2. Opening things

**Status:** tested · confirmed in daily use

Press the **open** hotkey, or tap **Command** twice. The notch grows into a box. Type the name of the thing. Press Enter. It opens, the notch closes, he says a line.

### You can be lazy

| You type | What happens | Why |
|---|---|---|
| `yt` | YouTube | `yt` is a nickname (an *alias*) for YouTube |
| `you` | YouTube | the start of a name is enough |
| `y` | YouTube | even one letter, if nothing you use more starts with it |
| `ytm` · `ym` | YouTube Music | a nickname, or the first letters of each word |
| `song` | Next song | a later word of the name works too |
| `ytb`, `gthb` | YouTube, GitHub | skipped or missing letters are forgiven |
| `gnail`, `goggle` | Gmail, Google | small typos are forgiven (he shows a `?` and waits for Enter) |

Up to four matches show under what you type. The top one is what Enter opens. Tap or click another row to open that one instead.

**When two things match equally well, the one you open more often wins.** Type `d` and you get Downloads or Desktop depending on which you actually use. It learns this by counting, nothing cleverer.

Open the box and type nothing, and you see the four things you open most.

### Searching inside a site

Type a site's name, then what you want:

- `yt berserk amv` opens YouTube's search results for "berserk amv"
- `g how to tune a guitar` searches Google
- `gh dynamicnotchkit` searches GitHub

This works for any site that has a *search address* set (see [Adding your own things](#13-adding-your-own-things)).

### Extra words are ignored

`open youtube`, `play me some youtube`, `go to gmail`, `open the downloads folder` all work. Words like *open, play, me, some, the, go, to, please, set* carry no meaning, so they are dropped. This matters most when you talk.

### Which browser web pages open in

**Status:** tested · confirmed in daily use (pages open in the browser set in Settings)

Web pages open in **your Mac's default browser**: `yt cats`, `gmail`, a saved link pulled back from the notch, all of it, exactly like clicking a link anywhere else.

You can pick a browser instead in **Settings → General → Open web pages in**:

- **Search**, an open-source browser by the same author (`"browser": "com.officecommun.search"`). Consigliere asks for it by its bundle identifier and hands it the address, so pages go there whatever your default browser is. Search cannot be told a profile, so a page opens in whichever Search window is in front.
- **Brave** (`"browser": "com.brave.Browser"`). Then each site entry's Brave profile counts, `personal` or `work`, and Brave is launched with that profile directly. Tell Consigliere the folder name of each profile, or sites open in the wrong one: in Brave, in your personal profile, open `brave://version` and look at **Profile Path**; the last part is the folder name (`Default`, `Profile 1`, …). Do the same in your work profile. Put the two names in **Settings → Advanced → Mac → Brave personal profile folder** and **Brave work profile folder** (shown only while Brave is chosen).

If the browser you picked is not installed, pages open in your default browser.

### If he does not know it

If it is a single word he does not know, he shows `?`, says something like "Never heard of it", and nothing opens. Add it (section 13). If it is several words, he treats it as a question (section 10).

---

## 3. Talking instead of typing

**Status:** tested (spoken words go through the same matcher) · not yet confirmed on a Mac · needs the Mac's microphone

**Hold** the talk key (the right **Option** key, or the talk hotkey), say the name, **let go**. Letting go is what tells it you have finished, which is why it is faster than a button you tap.

- Speech is recognised by Apple's recogniser, on the Mac itself when your language supports it. When it does not, macOS sends the sound to Apple to be recognised. See [`PRIVACY.md`](../PRIVACY.md).
- It listens for your Mac's own language and region (System Settings → General → Language & Region). To expect another accent, pick one in **Settings → Advanced → Language for talking** (`speechLocale`), a list of every language Apple can hear on your Mac: English (India) for English as spoken in India, English (United States), English (United Kingdom), and so on. Choosing saves it; "✓ Saved" shows beside it.
- You do not say "Consigliere". Just say the thing: "YouTube", "open Spotify", "timer ten minutes".
- Mishearings are handled: "you to" and "get hub" land on YouTube and GitHub.
- **If he is not sure, he does not guess.** He shows his best guess with a `?` and waits for Enter. Opening the wrong thing is worse than opening nothing.

Expect to type more than you talk. Typing `yt` is faster than speaking, and it works in class.

**With Bluetooth headphones on**, it listens with the MacBook's own microphone, not the headphones'. Using the headphone microphone would drop them into muffled "call quality" sound while music plays. The same goes for any microphone that is not the Mac's own or on a cable (an aggregate device, BlackHole). A wired or USB microphone you plug in is used as it is. (Not yet confirmed by listening.)

### Hearing you with Gnani

**Status:** tested (the sound file, the form, every kind of answer) · the real service answers as the code expects (checked without a key) · not yet confirmed with a key

Apple's recogniser is weakest with Indian English, Hindi, and the two mixed. [Gnani](https://gnani.ai) (their speech service is called Vachana) is built for that. Turn it on in **Settings → General → Talking → Hear me with Gnani**. A **Gnani API key** field then appears: get a key at [app.gnani.ai](https://app.gnani.ai) and paste it there. It goes into the Keychain. The key is for your own Gnani account, and Gnani's own terms apply to it. A command is a couple of seconds of sound.

How it works: Apple still listens while you hold the key, so your words appear in the box as you speak. When you let go, the sound (at most 30 seconds, kept only in memory) goes to Gnani once, with the names of your things as hints. If Gnani answers within 3 seconds (`gnani.timeoutSeconds`), its words are used; if it has no key, fails or is slow, Apple's are. So turning it on can never make talking worse, only, at worst, a little slower.

- **Language:** a list. *This Mac's language* (the default) uses your Mac's own language and region. *English and Hinglish (India)* (`en-IN`) writes what you say in English letters, which is what the box matches: pick this one for opening things. *Hindi and English* (`hi-IN,en-IN`) also writes Hindi, in Devanagari. *Any Indian language* (`indic-auto`) lets Gnani work out which one you speak. Hindi, Bengali, Gujarati, Kannada, Malayalam, Marathi, Punjabi, Tamil and Telugu can be picked alone; they come back in their own script. Choosing saves it; "✓ Saved" shows beside it.
- **Who heard you:** with Gnani on, the box says *heard by gnani* or *heard by apple* where it usually says *hold to talk*, so you know whose words were used.
- **Hinglish works:** "bhai spotify open karde", "spotify khol do" and "yaar youtube chala de" open the thing. Words like *bhai*, *yaar*, *khol*, *chala*, *karde* are dropped around a name, the same way *open* and *please* are.
- **If it seems to do nothing,** `cat ~/.consigliere/gnani.log`. Each line says how long the request took and whether it worked (never the sound or the words). `401 INVALID_API_KEY` means the key is wrong; `429 RATE_LIMITED` means two requests in one second.

---

## 4. Saving things (the stash)

**Status:** tested · not yet confirmed on a Mac

You find something good and want it later. Three ways to save it, none of which ask you a single question:

1. **Drag it onto the notch.** A link, some text, an image, a file. The notch swallows it.
2. **Press the save hotkey** (or tap **Control** twice) while looking at a page in Search, Brave, Chrome, Arc, Edge or Safari. It saves that tab. A private tab in Search gives nothing. No window appears.
3. **From your iPhone:** a share-sheet shortcut. See `docs/IPHONE.md` for the build steps. There is a matching **Bored** shortcut for getting things back on the phone, and both work for someone who only has an iPhone.

There are no folders and no tags. The moment a saving tool asks where something goes, people stop using it.

Saving the same thing twice does not make a duplicate. It just counts as freshly saved.

---

## 5. Getting things back

**Status:** tested · not yet confirmed on a Mac

Other "save for later" tools make you go and look. Consigliere hands things back at the moment you were about to go looking for a distraction anyway.

**Click the notch**, or type `bored`. He opens **one** thing you saved.

- For a few seconds a small **another** button shows. Click it and he puts that one back and opens a different one. No commentary.
- Something you opened is never served again.
- He alternates between things from the last two weeks and older things, so old finds do not rot at the bottom.
- Something you skip three times goes to the back of the queue.
- If the stash is empty he says so. No guilt.

---

## 6. Bookmarks that remember where you stopped

**Status:** tested · not yet confirmed on a Mac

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

## 7. The timer

**Status:** tested · confirmed in daily use · the Clock shortcut is confirmed; the Clock app side is not yet confirmed

`timer 10` starts a ten-minute timer. Where it runs depends on whether you have made two small shortcuts:

- **With the shortcuts** (recommended), the timer runs in the Mac's own **Clock** app. Its countdown sits in the menu bar, where Clock's own pause and cancel work, and the Mac rings when it ends. Consigliere draws nothing beside the notch and says nothing at the end. `timer stop` cancels the Clock timer.
- **Without them**, or if a shortcut fails, Consigliere runs its own timer: the time left shows beside the closed notch, and when it ends he tells you. (You asked him to, so rule 4 holds.)

A job you **start** (section 20) always uses Consigliere's own timer, because at the end it asks whether the job is done.

### Making the two shortcuts (once, about two minutes)

You do not need them: without them `timer 10` simply runs Consigliere's own timer beside the notch. Make them if you would rather have the Clock app's timer in the menu bar.

**The first one, `Consigliere Timer`.** It receives a number of seconds from Consigliere and starts a Clock timer that long.

1. Open the **Shortcuts** app (it is in Applications, or press ⌘Space and type Shortcuts).
2. **File → New Shortcut.** Click the name at the top of the new window and type exactly `Consigliere Timer`: capital C, capital T, one space, nothing after it. The name is how Consigliere finds it.
3. On the right is a search box for actions. Type `get numbers` and drag **Get Numbers from Input** into the empty shortcut. It should read *Get numbers from Shortcut Input*. (If it says something else in blue, click that and choose **Shortcut Input**.)
4. Search for `start timer` and drag **Start Timer** (it has the Clock icon) in under the first action.
5. In Start Timer, click the blue duration. Choose the **Numbers** variable (the output of the first action) as the amount, and set the unit to **seconds**. It should read *Start a timer for Numbers seconds*.
6. Close the window. Shortcuts saves by itself.

**The second one, `Consigliere Timer Stop`.** It cancels the Clock timer, for `timer stop`.

1. **File → New Shortcut**, named exactly `Consigliere Timer Stop`.
2. Search for `cancel timer` and drag in **Cancel Timer** (Clock). Nothing to fill in. Close the window.
3. If your Mac's Shortcuts has no Cancel Timer action, skip this one: cancel from the timer in the menu bar instead, and `timer stop` will remind you of that.

**Check it.** In Terminal: `shortcuts list | grep Consigliere` should print both names, spelled exactly as above. Then `echo 30 > /tmp/t.txt && shortcuts run "Consigliere Timer" --input-path /tmp/t.txt` should put a 30-second timer in the menu bar. The first time, macOS may ask whether Shortcuts may use Clock: allow it.

Consigliere looks at the list of your shortcuts when it starts and again every five minutes (half a minute if the Shortcuts app did not answer), so new ones are noticed without a restart. It only looks at the names; it never reads what is inside a shortcut. If a shortcut exists but fails when run, that one timer falls back to Consigliere's own.

**Why there is no ready-made file to double-click.** A shortcut can be shared as a file: in Shortcuts, right-click it → **Share → Export File**, and anyone can double-click the `.shortcut` file to add it. But macOS only opens shortcut files that Apple's servers have signed, and the file holds the internal names of the Clock actions, which differ between macOS versions. None was exported from a Mac where it is known to work, so none ships with Consigliere rather than one that might not open. If you make them and they work, exporting them (Share → Export File, "Anyone") and adding the two files to the project would let the next person skip these steps.

### Picking a length without typing it

Type just `timer` and the notch shows a new timer: the length in big numbers, **−** and **+** (a minute each, or the ↑ ↓ arrows), a row of usual lengths (1, 5, 10, 15, 25, 45, 60 minutes) and **start** (or Enter). It remembers the last length you used.

### Typing a length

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

Shortest is one second, longest is 24 hours. There is one timer at a time. If he cannot read what you typed ("timer soon"), he says so and starts nothing.

### Controlling Consigliere's own timer

These apply when the timer is Consigliere's own (no shortcuts, or a started job). A Clock timer is controlled from the menu bar.

- **Click the time** beside the notch, or type `timer` on its own. The timer screen opens: a ring that drains, the time left, when it ends, and **pause / resume**, **+1 min**, **+5 min** and **cancel**.
- `timer stop`, `stop timer`, `cancel the timer`: stops it straight away.
- The menu (section 15) → **Cancel the timer** also works.
- Adding time to a timer that has just finished starts it again from now.

While the screen is flipped (section 9) there is no notch to sit beside, so the time is only visible on the timer screen.

---

## 8. Notes and reminders

**Status:** tested (reading the time out of what you typed) · works in the phone prototype · not yet confirmed on a Mac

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

**Not understood yet:** calendar dates like "25 September" or "the 3rd". Say `in 4 days`, or open Reminders and set it there.

The first time, macOS asks whether Consigliere may add to your Reminders and control Notes. Say yes once.

---

## 9. Flipping the screen

**Status:** upside down confirmed, including with an HDMI screen connected · on its side (`flip 90`, `flip 270`) new and not yet tried on a Mac · uses a private part of macOS (see below)

Type `flip` (or `one eighty`, `180`, `rotate`, `upside down`) and the screen turns upside down. Type `flip 90` (or `90`, `sideways`) or `flip 270` (or `270`) and it lies on its side, one way or the other. Each one again puts it back upright; going from one to another goes straight there. You can also hold the talk key and say "one eighty".

It turns the laptop's own screen whenever the lid is open, even with an HDMI screen plugged in; with the lid closed it turns the external screen. There is no "are you sure?" step: if you did not mean it, say it again.

**With an HDMI screen plugged in.** There are several ways to ask macOS to rotate a screen, and one that works with the laptop alone can be quietly ignored once a second screen is connected. So Consigliere asks one way, watches whether the screen actually turned, and if not, asks the next way, up to three. It can take a second or two longer than usual. Only then does he speak. If you are *mirroring* (the same picture on both screens), macOS treats the pair as one screen; Consigliere tries that too, and if macOS still refuses he tells you to switch the HDMI screen to **Extended display** in System Settings → Displays.

If it ever fails, the notch says why, and the full story of the last attempt is in `~/.consigliere/flip.log`. To see it, paste this into Terminal on its own:

```
cat ~/.consigliere/flip.log
```

**How it works, and the catch.** macOS has no public way to rotate a screen. System Settings uses a private part of macOS (a framework called MonitorPanel), and Consigliere calls the same thing, the same way the open-source app Rotator does. Private means Apple can change it in any update: if `one eighty` stops working after a macOS update, that is why, and `App/Consigliere/ScreenRotator.swift` is the file to fix.

While the screen is upside down the notch is at the bottom, so Consigliere appears as a small floating pill at the top of the laptop screen instead (it stays on the laptop even with an HDMI screen connected), and dragging onto the notch and clicking it do not work until you flip back. Everything you type still works, including `bored`.

---

## 10. Ask

**Status:** tested (recognising a question, what gets sent, splitting the answer) · not yet confirmed with a real key, from either provider · needs your own Ollama or Anthropic API key (both paid)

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

**The answer** appears in the notch all at once when it is ready: at most three short sentences, plain English. If the best answer is a command, it sits on its own line with a **Copy** button. The notch stays open until you dismiss it.

**"This" means what you copied.** Ask `explain this` or `what does this mean` and whatever you last copied (an error message, a line of code) is sent along. If your question does not say *this* or *these*, your clipboard is never read or sent.

**What it knows and does not know.** It answers from what the model already knows. It is very good at "how do I", "what is", "what does this error mean". It **cannot look things up**, so it does not know today's score, this week's news or current prices, and it is told to say so rather than guess. It can also simply be wrong, and a three-sentence answer has no sources. For anything that matters, check.

**Who answers, and what it costs.** Ask is bring-your-own-key: you pick a **provider** and paste your own API key, and questions go straight from your Mac to that company. Nothing is hosted by this project, and nobody else pays for your questions. Both providers are paid services; see their pricing pages:

- **Ollama** ([pricing](https://ollama.com/pricing)), Ollama's cloud. Nothing runs on your Mac; the Ollama app is not used, so it takes no memory. Default model `gemma4:31b`.
- **Anthropic** ([pricing](https://www.anthropic.com/pricing)), the company that makes Claude. Default model `claude-opus-5-5`.

If the provider refuses (a wrong key, no credit left), the notch shows its own message ("Ollama said no: …").

Settings, in **Settings → Ask** or under `ask` in the config:

- **Provider** (`provider`) — `ollama` (the default) or `anthropic`. Each has its own key; switching does not forget the other one.
- **Model** (`model`) — which model answers. Empty, or a model that belongs to the other provider, means the provider's default. For Ollama, any name from `curl https://ollama.com/api/tags` (for example `gpt-oss:120b`), written **without** the `:cloud` ending the Ollama app uses. For Anthropic, a model id such as `claude-sonnet-5-5` or `claude-haiku-5-5`.
- **Effort** (`effort`) — for models that think before answering: `low`, `medium` or `high`. Empty by default, which leaves it out.
- `maxTokens` — the longest reply allowed, thinking included. (Anthropic's current models think before answering, so they are always given at least 16,000; a short answer still only costs what it uses.)
- **Prices** (`inputUSDPerMillionTokens`, `outputUSDPerMillionTokens`) — only used to keep a count against the budget. At 0, Anthropic's list price for the model is used if Consigliere knows it; Ollama's plans are paid by the month, so nothing is counted for it.
- **Monthly budget** (`monthlyBudgetUSD`) — a ceiling per month in US dollars, shared with smart jobs (section 20). When this month's count reaches it, he says so and stops asking. **A budget of 0 means no limit.** The count is kept on your Mac (`ask-spending.json`); it is an estimate from the token counts the provider reports, not your bill.

The API key is stored in the Mac's Keychain, never in the config file. Questions are sent to the provider you chose and nowhere else, and only when you press Enter on an **Ask** row. The one other thing ever sent there is a new job for smart jobs (section 20), which is off unless you switch it on.

**Connecting your key.** Make a key: for Ollama, sign in at ollama.com, then *Settings → Keys* (ollama.com/settings/keys) → *Add API key*; for Anthropic, at console.anthropic.com/settings/keys. Click the gear (or type `settings`), open **Ask**, choose the **Provider**, paste the key into **API key**, and close the window. It goes into the Keychain. Ask `capital of italy` to check it works.

**In the phone prototype** the same feature runs through your Claude account instead of an API key, so the first question asks your permission.

---

## 11. The voice

**Status:** tested (which line, how often, no repeats) · not checked on its own on a Mac

### What he says

Lines live in one file, `lines.json`. Each belongs to a category: opening a site, opening an app, saved, pulled, another, empty stash, unknown, timer done, job done, and so on.

Some things have their own lines. Open YouTube and you usually get a YouTube line; otherwise a general one. He never repeats any of the last five lines he used in a category.

**The rules every line follows:** eight words or fewer. About the task or about you, never about Italians. Never advice, never a question, never a comment on how long you have been doing something.

You can add, cut or rewrite lines by editing the file. Nothing else needs to change.

### How he sounds

A macOS **Italian** system voice reads the English text, which gives a thick accent for free. Better Italian voices can be downloaded in System Settings → Accessibility → Spoken Content → System Voice → Manage Voices.

### How often

The text line **always** shows. Whether it is also *spoken* is a dial:

- `theme.voice.frequency` — 0 is never, 1 is every time. Default 0.6. The variety and this dial are what keep him funny after the hundredth time.
- `speak` — the master switch.
- **Mute** — in the menu (section 15). For class and the office.

---

## 12. Sounds and touch

**Status:** sounds made, and playing in the phone prototype · the map of which sound goes with what is tested · not checked on its own on a Mac

Seven small sounds, all soft and glassy, none longer than a second. They are generated, not downloaded: the script that makes them is `scripts/make_sounds.py`, so any of them can be reshaped.

| Sound | When |
|---|---|
| open | the notch opens for typing |
| close | you dismiss it yourself. When it closes by itself after a line, it stays silent. |
| save | something goes into the stash, a note or reminder is made, a bookmark moves |
| pull | he hands something back, or you ask for another |
| nope | he does not know what you typed |
| answer | an answer has arrived |
| done | the timer ends, or a job is done |

Opening a site or an app makes no sound. The thing appearing is the feedback.

**Touch:** the Mac's trackpad gives a small tap when the notch opens, when something is saved, when he does not know what you typed, when a job is done and when the timer ends. You only feel it while a finger is resting on the trackpad.

Settings, under `feedback` in the config (or **Settings → Voice and sound**): `sounds` (on or off), `volume` (0 to 1), `haptics` (on or off). Muting the voice does not mute these, and the other way round.

---

## 13. Adding your own things

**Status:** tested · settings window confirmed in use

**The settings window.** Dark, in the notch's colours, with pages down the side: **General** (the shortcuts and whether they are listening, his voice on or off, the browser, talking), **Things**, **Music**, **Jobs**, **Voice and sound**, **Ask**, and **Advanced** (hotkeys, the character's files, the menu bar icon, the config file). Settings you change rarely are folded under a grey **›** line on their page. Every change saves itself half a second later (the word *saved* flashes under the name), so there is no Save button.

Open it with one click on the **gear** (top right of the open notch, or the gear icon in the menu bar), with **⌘,** while the notch is open, or by typing `settings`.

Everything he can open is an **entry**. You add entries in the settings window, so you never have to touch a file. An entry has:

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

**Apps.** You do not need an entry for an app at all: every app installed on this Mac (in Applications, Utilities, Apple's own apps, and `~/Applications`) opens by typing its name. `prime` finds Prime Video, `calc` finds Calculator. Your own entries always come first, and the things you open most rise to the top. To switch this off, turn off **Every app on this Mac opens by name** in Settings → General.

Make an entry for an app when you want a nickname (`wa` for WhatsApp, say) or to fix which app a name opens. **Add an app** opens the usual file picker on your Applications folder: pick the app and Consigliere fills in everything, icon included. On an existing app entry, **Choose app…** swaps the app. You never need to know a "bundle identifier"; if one in the config is wrong, Consigliere still finds the app by its name.

If a new name is exactly the same as one you already have, it warns you.

### Your own commands

**Status:** built and tested in code; not yet tried on the Mac.

A small program of your own in `~/.consigliere/commands/` can be run by name, like `weather rome`. What it prints becomes his line, or a list to pick from. How to write one, and why only that folder can run: `docs/COMMANDS.md`.

---

## 14. Look and feel

**Status:** confirmed in daily use · the phone prototype still shows an older look (Aurora)

The look is **Nocturne, liner notes**: the back of a CD booklet, at night.

- **The notch** stays black like the hardware. Along its bottom edge runs one thin line of steel-blue light, and a little film grain sits on its surface. A faint cold light surrounds it while it is open.
- **Type.** What matters is in thin Helvetica Neue, large, lowercase. Everything else (hints, where a thing opens, the time left) is in small monospaced type, IBM Plex Mono, which ships inside the app.
- **Lists** read like a track list: `01 youtube ········ search`. The highlighted row gets a hairline of steel on its left edge, not a filled box. Rows are separated by hairlines.
- **His line** appears quietly after a dash, lowercase, in steel: `— it's done. don't ask how.`
- **The timer** is a big thin countdown over a thin steel bar.
- **Buttons** are outlines with a small monospaced label. There are no coloured fills anywhere.
- **One accent colour.** Everything that is not ink is the same steel blue.

What you can change without touching code, under `theme.look` in the config:

| Key | Default | What it does |
|---|---|---|
| `accent` | `#A9BBD6` (steel) | the one accent colour: the row marker, his line, the rim of light |
| `glowColors` | `#7890C8`, `#16233C`, `#0B1222` | the faint light around the open notch, inner to outer |
| `glowStrength` | `0.35` | 0 turns that light off |
| `grain` | `0.06` | how visible the film grain is; 0 turns it off |
| `textSize`, `caretBlinkMs` | `19`, `600` | base text size; cursor pulse |

The motion is set by `theme.motion.stiffness` and `damping` (section 16).

A config from before this look (it has no `accent`) moves to it automatically when Consigliere starts. Text size and motion are kept.

On a screen with no notch (an external monitor, or while the screen is flipped), it appears as a small floating pill at the top centre. The settings window stays a normal Mac window.

---

## 15. Hotkeys

**Status:** tap shortcuts confirmed in daily use · the older hotkeys not checked one by one

**Tap shortcuts.** Nothing to type out, so nothing to get wrong:

| Do this | It does |
|---|---|
| tap **Command** twice, quickly | opens the box (again to close it) |
| tap **Shift** twice, quickly | opens the music player (section 23) |
| tap **Control** twice, quickly | saves the page in front to the stash |
| hold the **right Option** key | talk; let go to run it |

**They need the Accessibility permission** (System Settings → Privacy & Security → Accessibility → Consigliere). Without it macOS hides the other keys you press, so ⌘C then ⌘V would look like tapping Command twice. So the taps stay off until it is allowed; **Settings → General → Shortcuts** says so and has an **Allow…** button. They start working the moment you allow it, with no restart. `cat ~/.consigliere/keys.log` shows whether it is listening and each double tap it noticed (which modifier, never other keys).

A tap is the key pressed alone and let go. Using Command, Option, Control or Shift normally (⌘C, ⌥E for an accent, ⌃C, ⌘-click) never counts, because another key was pressed. The same goes for holding right Option: if anything else is pressed while it is held (say ⌥⌘Space, with right Option a beat early), the listening stops at once and nothing runs. Switch them off with **Tap shortcuts** in Settings → General, or `hotkeys.gestures: false`.

**The older hotkeys work beside them**, except Talk: while the tap shortcuts are on, holding right Option is the only way to talk, so listening never starts by accident. Set them in **Settings → Advanced → Hotkeys**: click one and press the keys you want. They take effect half a second later.

| Hotkey | Does | Default | Config key |
|---|---|---|---|
| Open | opens the box in the notch; press again to close it | `opt+space` (⌥Space) | `hotkeys.open` |
| Talk | hold to talk, release to run (only while the tap shortcuts are off) | `ctrl+opt+space` (⌃⌥Space) | `hotkeys.talk` |
| Save | saves the front browser page to the stash | `ctrl+opt+s` (⌃⌥S) | `hotkeys.save` |
| Mark my place | moves a living bookmark to the page in front | `ctrl+opt+m` (⌃⌥M) | `hotkeys.mark` |

In the config file they are written as modifiers joined by `+`, ending in a normal key: `cmd`, `opt`, `ctrl`, `shift`, then a letter, a digit, `space`, `return` and so on. **A modifier on its own cannot be a hotkey on a Mac** (that is what the tap shortcuts are for); there must be a normal key at the end.

Inside the open notch: **Enter** runs the highlighted row, **↑ ↓** move the highlight, **Escape** closes, and so does a click anywhere else.

**The menu: Music, Settings…, Mute him, Cancel the timer (when Consigliere's own timer is running), Check for Updates… (once updates are set up for releases; see below), Quit Consigliere.** Right-click his head in the menu bar, or right-click or control-click the notch. ⌘, while the box is open goes straight to Settings. Right-clicking the notch can miss while something shows beside it, because the notch's own window catches the click first; the menu bar has no such problem. Hide the gear icon in **Settings → Advanced → Icon in the menu bar**, or `menuBarIcon: false` in the config; his head stays.

**The tutorial.** Three slides that cover the basics (opening things, keeping and getting back, the little tools); jobs, music and the character are only in this guide. They show once the first time Consigliere starts, and after that whenever you type `help`, or click **How it works** at the bottom of the settings window's sidebar. The hotkeys on the slides are whatever yours are set to.

**The setup page (new installs only).** On a Mac that has never run Consigliere, one page comes before the slides: which browser web pages open in (the Mac's default, or Search or Brave if they are installed), the language for talking (empty means the Mac's own), and the tap shortcuts, with an **Allow…** button for Accessibility. **Next** saves the choices into `config.json`, exactly as Settings would. A second page, **Teach him a name**, says what already opens (YouTube, Gmail, Google, GitHub, Spotify, Downloads, and every app by its name) and helps you add one page of your own: a name and an address, with a live line showing exactly what to type afterwards (`⌘ ⌘ news ⏎ → https://bbc.com/news`). **Skip** is fine. Then the slides follow. It shows only when `~/.consigliere/config.json` did not exist when the app started, so a Mac that already uses Consigliere never sees it. Everything on it is also in Settings. (Status: builds; not yet seen on a fresh Mac.)

---

## 16. The config file, key by key

`~/.consigliere/config.json`. It is created with sensible defaults the first time the app runs, and the settings window edits the same file. **Every key is optional**: leave one out and the default is used. If you make a typo that breaks the file, the app uses defaults for that run and **leaves your file alone**, so a mistake never wipes your settings.

```json
{
  "configVersion": 1,
  "hotkeys": { "open": "opt+space", "talk": "ctrl+opt+space", "save": "ctrl+opt+s", "mark": "ctrl+opt+m", "gestures": true },
  "browser": "",
  "brave": {
    "binaryPath": "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser",
    "personalProfileDir": "Default",
    "workProfileDir": "Profile 1"
  },
  "speak": true,
  "speechLocale": "",
  "gnani": { "on": false, "model": "prisma-v3.0", "language": "", "timeoutSeconds": 3 },
  "theme": {
    "motion": { "stiffness": 260, "damping": 24 },
    "look":   { "palette": "nocturne", "accent": "#A9BBD6", "glowColors": ["#7890C8", "#16233C", "#0B1222"], "glowStrength": 0.35, "grain": 0.06, "textSize": 19, "caretBlinkMs": 600 },
    "voice":  { "voiceName": "", "rate": 0.95, "pitch": 0.9, "frequency": 0.6 }
  },
  "ask":   { "provider": "ollama", "model": "gemma4:31b", "effort": "", "maxTokens": 1024, "monthlyBudgetUSD": 2 },
  "feedback": { "sounds": true, "volume": 0.5, "haptics": true },
  "includeInstalledApps": true,
  "jobs": { "dayStart": "09:00", "bedtime": "00:30", "cooldownMinutes": 45, "laterMinutes": 30, "maxLevel": 3, "roamMinutes": 3, "openListAt": "", "bindings": {}, "groups": [], "smart": false,
            "sync": { "reminders": false, "remindersList": "Consigliere", "calendar": "", "notes": false } },
  "character": { "folder": "~/.consigliere/character", "size": 64, "roam": false, "facesLeft": false },
  "music": { "player": "spotify", "look": "panel", "showBesideNotch": true, "lyrics": true, "startSpotifyHidden": true },
  "catalog": [ ]
}
```

| Key | Meaning |
|---|---|
| `hotkeys.*` | see section 15. `gestures` switches the tap shortcuts on or off. |
| `configVersion` | which set of defaults the file was written against. Leave it alone: Consigliere uses it to keep an older config's settings when a default changes (`docs/CONFIG_MIGRATION.md`). |
| `browser` | the bundle identifier of the browser web pages open in. Empty (the default) means your Mac's default browser. `com.officecommun.search` is Search, `com.brave.Browser` is Brave. |
| `brave.binaryPath` | only used while `browser` is Brave. Where Brave lives. Only change it if you installed Brave somewhere unusual. |
| `brave.personalProfileDir`, `brave.workProfileDir` | the folder names Brave uses for your two profiles (section 2 shows how to find them) |
| `speak` | master switch for the voice |
| `speechLocale` | the accent the Mac should expect when you talk to it. Empty (the default) means your Mac's own language and region. `en-IN` is English as spoken in India; try `en-US` or `en-GB` if it mishears you. Settings shows it as a list of languages by name. |
| `gnani.*` | hearing you with Gnani: on or off, the model (`prisma-v3.0` or `prisma-v2.5`), the language, and how many seconds to wait (section 3). The key is in the Keychain, not here. |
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
| `ask.*` | see section 10 |
| `feedback.*` | see section 12 |
| `includeInstalledApps` | every installed app opens by name without an entry (section 13) |
| `jobs.*` | the jobs list: when it opens, its folders, smart jobs, what words open what, and when he may come out (section 20) |
| `jobs.sync.*` | keeping the jobs in Reminders (`reminders`, `remindersList`), a calendar (`calendar`, its name) and Notes (`notes`); all off by default (section 20) |
| `character.*` | where his pictures are, how big he is, whether he may fly out (section 21) |
| `music.*` | `player` is `spotify` or `music` (Apple Music); the rest is the player in the notch (section 23) |
| `catalog` | your entries (section 13). One entry looks like this: |

```json
{ "name": "bat", "display": "Absolute Batman", "aliases": ["batman"], "kind": "site",
  "target": "https://…", "profile": "personal", "living": true }
```

`kind` is `site`, `app`, `path` or `tool`. For an app, `target` is its bundle identifier (for example `com.apple.Safari`). For a folder, it is the path (`~/Downloads`). `tool` is for built-in things: `timer`, `note`, `reminder`, `flip`, `flip90` and `flip270` (section 9), `help`, `pull` (what `bored` runs), `settings`, `jobs`, `done`, `diary`, `quiet`, `music`, `ipod`, `playpause`, `next`, `louder`, `quieter`, `volume`, `pet` and `home`.

---

## 17. Where your files live

| File | What it holds |
|---|---|
| `~/.consigliere/config.json` | every setting and every entry |
| `~/.consigliere/usage.json` | how often you open each thing, for tie-breaking |
| `~/.consigliere/line-state.json` | which lines he used recently, so he does not repeat |
| `~/.consigliere/captures.json` | the last 50 notes and reminders made from the notch, for the glance |
| `~/.consigliere/jobs.json` | today's jobs: what is done, skipped, still owed, and when he last came out |
| `~/.consigliere/character/` | your own drawn frames for the character, if you have any (section 21) |
| `~/.consigliere/characters/` | the characters made from pictures you uploaded, one folder each (section 21) |
| `~/.consigliere/images/` | images you dropped on the notch |
| `~/.consigliere/commands/` | your own commands, and nothing else may run (`docs/COMMANDS.md`) |
| `~/.consigliere/command-preferences.json` | the settings your commands ask for (passwords go to the Keychain) |
| `~/.consigliere/catalog-migrations.json` | which built-in commands have already been offered to your config |
| `~/.consigliere/ask-spending.json` | this month's count for the Ask budget (section 10) |
| `~/.consigliere/spotify-library.json` | your Spotify library, for the player (section 23) |
| `~/.consigliere/lyrics/` | the words of songs already looked up (section 23) |
| `~/.consigliere/*.log` | step-by-step logs for when something goes wrong: `notch.log`, `music.log`, `flip.log`, `keys.log`, `gnani.log` |
| iCloud Drive `/Consigliere/stash.json` | the stash. If iCloud Drive is off, it lives in `~/.consigliere/` instead. |
| iCloud Drive `/Shortcuts/Consigliere/` | the three small text files the iPhone shortcuts and the Mac pass back and forth (`docs/IPHONE.md`) |

All plain text. You can open, read and back up any of them. If the stash file is ever damaged (a half-finished sync, say), the app moves it aside under a new name and starts a fresh one. **It never deletes it.**

Keys (Ollama, Anthropic, Gnani, Spotify, and passwords your commands ask for) are kept in the Mac's Keychain, never in these files.

---

## 18. When something goes wrong

| Problem | Likely cause | Fix |
|---|---|---|
| A site opens in the wrong browser | `browser` in the config names another browser, or none (your Mac's default) | Settings → General → Open web pages in |
| A site opens in the wrong Brave profile (Brave only) | the profile folder names in the config are wrong | find the real names (section 2) and set them in Settings → Advanced → Mac |
| Hold-to-talk does nothing | microphone or speech permission was refused | System Settings → Privacy & Security → Microphone, and Speech Recognition |
| Music in Bluetooth headphones turns muffled while Consigliere listens | it is using the headphone microphone (it should pick the MacBook's) | see `BLIND_SPOTS.md` B17a; meanwhile set System Settings → Sound → Input to the MacBook's microphone |
| The tap shortcuts do nothing | Accessibility is not allowed | Settings → General → Shortcuts → Allow…, then `cat ~/.consigliere/keys.log` |
| Save hotkey does nothing | macOS blocked Consigliere from asking the browser for its tab | System Settings → Privacy & Security → Automation → allow Consigliere to control your browser |
| `timer 10` shows the time beside the notch instead of in the menu bar | the Clock shortcuts are missing or misnamed | make them (section 7); names must match exactly |
| The voice is not Italian | no Italian voice installed | System Settings → Accessibility → Spoken Content → System Voice → Manage Voices → Italian |
| Settings seem ignored after you edited the file | a typo broke the file, so defaults are in use | fix the typo. Your file was not touched. |
| His head is missing from the menu bar | the menu bar is full, so macOS hid him | ⌘-drag other icons out, or quit some; `cat ~/.consigliere/notch.log` shows what he decided |

---

## 19. What is confirmed and what is not

| | |
|---|---|
| **Confirmed in daily use** | opening sites, apps and folders by name; the notch and the Nocturne look; the settings window and your own entries; the timer; flipping the screen, including with an HDMI screen; music by name on Spotify; jobs; the character, his head in the menu bar, and `pet`; the install script |
| **Built and tested, not yet confirmed on a Mac** | hold-to-talk, with or without Gnani; Ask, with Ollama or Anthropic; notes, reminders and the diary; the stash; living bookmarks; the Focus filter; the iPhone shortcuts; Apple Music; opening pages in Search; smart jobs against a real service; lyrics; the first-run setup; uploading a picture as the character; your own commands; `flip 90` and `flip 270`; keeping Spotify hidden when it starts by itself; updates through Sparkle |
| **Not built** | calendar dates like "25 September" in reminders; live web search in Ask; a Mac App Store version (it uses a private framework and is not sandboxed) |

The automated tests: 116 in JavaScript (`node --test reference-js/*.test.js`) and 159 in Swift (`swift test`), 275 in all, run on every push by GitHub's cloud Mac, which also builds the app. Every runtime guess that could not be checked without a Mac, with what to try if it is wrong, is in `BLIND_SPOTS.md`.

---

## 20. Jobs

**Status:** tested (reading jobs, what opens each one, when he comes out, carrying jobs over, folders, what smart jobs send and how replies are checked) · confirmed in daily use · scrolling past five jobs not yet confirmed · smart jobs not yet run against the real service

The day's to-do list, the family-business way: they are **jobs**. The thing that makes this one different from a diary is that every job knows **what to open**. You never have to go and find the book or the course: **start** opens it.

**Type `jobs`** (or click his head in the menu bar) and the checklist opens in the notch:

- **Add** by typing in the line at the bottom and pressing Enter. Commas add several at once (`read 30 min, gym, call mom by 10pm`). The line stays ready for more.
- **Tick** a box and the job is done, with a small pixel explosion and a sound. Tick it again if you did it by mistake.
- **start** (on jobs that know what to open) opens it and starts a timer for the job's length.
- Click **⋯** at the end of a job (or right-click it) to delete it, mark it done or move it.
- **More than five jobs?** The list shows five at a time and scrolls (trackpad or mouse wheel) for the rest; the add line always stays in view. A job you add scrolls into view.
- **Escape**, or a click anywhere else, closes the list.

**The list can open by itself once a day.** It is off until you switch on **Settings → Jobs → The list opens by itself** and pick a time (`jobs.openListAt`, for example `10:00`; empty, the default, means never). Then, every day, the list opens the first time you are at the Mac after that time (not while a Focus mode with his filter is on, and not after `quiet`), so the day starts with a look at what is on the books. It opens without taking the keyboard, so nothing you are typing lands in it; click the line at the bottom to add. Untouched, it closes after a minute.

Shortcuts from the box, if you prefer them:

| You type | What happens |
|---|---|
| `jobs read 30 min, swift course` | adds them without opening the list. He says back what he understood. |
| `done read` | that job is done. `done` on its own finishes the one you started. |
| `quiet` (or `hush`, `leave me alone`) | he stays in the notch until tomorrow |

- **Commas** separate jobs. "and" does not, so `call mom and dad` is one job.
- **How long**: `30 min`, `for an hour`, `half an hour`, `1.5h`. Starting the job starts a timer that long; when it ends he asks *done?*
- **When**: `by 10pm`, `at 6`, `in 20 minutes`: the same times reminders understand (section 8).
- Saying the same job again (`read 45 min`) updates it instead of adding a second one.

**What starts a job.** He looks for one of your things in the job's words: `read` opens Books, `gmail` opens Gmail, `finish the swift course` opens your entry called `swift course` (make it a living bookmark, section 6, and it opens where you stopped). If nothing fits, **start it** opens the box and asks *what opens "practice guitar"?*: whatever you open next becomes that job's starter, and the first word is remembered (`practice` → that thing) for every later job. These learned words live under `jobs.bindings` in the config.

**Folders.** The list starts as one plain list. To sort it into folders, name them in **Settings → Jobs → Folders** (commas between them, for example `work, general`), or under `jobs.groups` in the config. No code needed. Empty them again for one plain list. The examples below assume folders called `work` and `general`.

- Click a folder's header to fold or unfold it. Folded folders stay folded the next time the list opens. A folded folder with something due shows a small square and *1 due*, so nothing hides.
- Type `work: email the landlord` to put a job straight into *work*. Only a folder that exists counts, so `call at 6:30` stays as it is.
- **⋯** (or right-click) → **Move to** changes a job's folder.
- Jobs in no folder sit under **other** at the bottom.

**Smart jobs (off until you switch them on).** When the plain rules cannot tell what opens a new job, or which folder it belongs in, he asks the model you set up for Ask (section 10): `email the landlord` gets Gmail and *work*, `practice guitar` gets *general* and nothing to open. The job appears at once; the answer fills in about a second later, and only fills what is still empty. Anything you typed or picked yourself always wins. The model can only pick names that exist, so it can never invent an app. A reply wrapped in a sentence or a code fence is still read.

- Switch it on with **Settings → Jobs → Ask helps sort new jobs**, or `jobs.smart: true`. It also needs an Ask key (Settings → Ask). Without both, nothing is sent and everything works as before.
- What is sent: the new job's title, the *names* of your apps and entries, and your folder names. Never addresses, notes or anything else. Jobs the plain rules already placed (`read` → Books) are never sent. Details in [`PRIVACY.md`](../PRIVACY.md).
- It uses the same provider, key and monthly budget as Ask, and is paid for the same way.
- Switch it off the same way, or `jobs.smart: false`.

**Owed.** A job you did not finish moves to tomorrow, owed one more day. Nothing is lost, and nothing counts a streak; it just says *owed 3 days*.

**The day** runs from 04:00 to 04:00, so a job typed at one in the morning belongs to the evening before.

### Jobs in Reminders, your calendar and Notes

**Status:** built and tested (every rule below, in JavaScript and Swift) · not yet confirmed on a Mac

All three are off until you switch them on in **Settings → Jobs → Sync**. Everything stays between this Mac and Apple's own apps; iCloud carries it to your iPhone. macOS asks once before Consigliere may use Reminders, Calendar or Notes.

**Keep jobs in Reminders** (`jobs.sync.reminders`) works both ways with one list, *Consigliere* unless you name another (`jobs.sync.remindersList`; it is made if missing).

- Every job becomes a reminder: its title, today at its time if it has one, and its length in the notes (*30 min*). Ticking a job ticks the reminder. Skipping one ticks it too, with *skipped* added to its notes. Changing a job's time moves the reminder. Deleting a job deletes its reminder.
- On your phone: tick a reminder and the job is done; untick it and the job is back on the list; rename it and the job is renamed; give it a time today and the job takes it; delete it and the job goes. Move it to another day and it leaves today's list, and comes back as a job on that day.
- A new reminder in the list, due today or with no date, becomes a job, read the same way as typing (`read 30 min by 10pm` becomes *read*, 30 minutes, by 22:00, and the reminder is tidied to match). Reminders for another day are left alone until that day.
- A job carried over to the next day keeps its reminder.
- If Consigliere cannot read the list (no permission, or an error), it changes nothing, so a failed look never deletes jobs. If every linked reminder vanishes at once (the list was emptied or replaced), the jobs are kept and put back in the list, not deleted.
- Reminders get no alarm, so your phone does not buzz for jobs. Sync runs about a second after each change, and whenever Reminders reports one.

**Put timed jobs in a calendar** (`jobs.sync.calendar`, the calendar's name; empty is off) is one way: a job with a time gets an event at that time, lasting its length (30 minutes if it has none). Changing the time or title updates the event; a job that loses its time, or is deleted, loses its event. Done jobs keep theirs, as a record. An event deleted in the calendar is made again while the job still has a time. **Google Calendar works too, with no sign-in in Consigliere:** add your Google account in **System Settings → Internet Accounts** with Calendars on, and its calendars appear in the picker.

**Write the day's jobs to Notes** (`jobs.sync.notes`) keeps one note per day, titled like *Jobs · Tuesday 15 December*, with ☐ and ☑ for each job (and folder headings if you use folders). It is rewritten whenever the list changes, so do not write in it; use the diary (section 22) for that.

---

## 21. The character

**Status:** confirmed in daily use (`pet`, his head in the menu bar, your own GIF) · the timing of when he may come out is tested · the Focus filter not yet confirmed

A small pixel character lives in the notch. He sits beside his lines when the notch opens, and his head sits in the menu bar.

**His head in the menu bar.** His head is always in the menu bar, as an icon of its own among your other menu bar apps. It takes its own slot, so it never covers another app's icon.

- **With an active job** (not ticked off and not skipped; one you started, put off with **later**, or that has a time later today still counts), he moves: about 4 seconds of his idle animation, then still, again about once a minute.
- **With no active job** he sits still.
- **Click him** for the jobs list. With nothing active, the list opens with the **add a job** line ready to type in.
- **Right-click him** for the menu (section 15).
- **⌘-drag** him to wherever you want him in the menu bar; he remembers the spot. In the menu bar he faces the other way from the notch.

He changes the moment a job is added, ticked or skipped, and hides or comes back the moment he leaves the notch or gets home after `pet`. The jobs are looked at again at least every 5 minutes as well, just in case. If he is ever missing while a job is due, `cat ~/.consigliere/notch.log` shows which build is running and what it decided.

**He does not come out about jobs.** A waiting job shows his moving head in the menu bar, and that is all. Only if you switch on **Settings → Jobs → He may fly out of the notch** (`character.roam`) does he also fly out silently when a job is due; a click then opens a card with **start it · later · skip today**, and while he is out the head is not shown. With that switch on:

- **He gets bolder when ignored.** If nobody clicks him for three minutes he flies home, and next time he comes out bolder: first he bobs under the notch, then drifts along the top, then wanders the upper third bigger, then loops round the middle of the screen twice the size. Any click resets him.
- **He never speaks first.** The voice only comes once you click.
- **He leaves you alone** before `jobs.dayStart` (09:00), when nobody has touched the Mac for five minutes, for 45 minutes after each visit (10 for jobs with a time), during `quiet`, and in Focus modes you choose:
  **System Settings → Focus → (say, Study) → Focus filters → Add filter → Consigliere → switch on "Stay in the notch".** In those Focus modes only his head shows, in the menu bar.
- **Bedtime.** After `jobs.bedtime` (00:30) he comes out about one job only: bed. **going** closes the books (section 22) and he stops; **10 more** gives you ten minutes.
- **Mouse clicks go through.** He is in a window exactly his size, so a click anywhere else lands on whatever is underneath.

**Playing with him.** Type `pet` (or `come here`, `here boy`, `buddy`, or click him at the top of the jobs list) and he flies out of the notch to wander around the screen. Then:

| You | He |
|---|---|
| rub the mouse over him | pixel hearts float up, he wiggles, and now and then says something (in a speech bubble, and out loud) |
| click him | hops, one heart |
| drag him and let go fast | gets thrown: tumbles, bounces off the edges of the screen, sees stars, rights himself, grumbles |
| right-click → **Follow me** | chases your cursor for twenty seconds |
| right-click → **Fetch**, then click anywhere | flies to where you clicked (the click also lands on whatever is there) |
| right-click → **Go home**, or type `go home` (`go back`, `go away`, `back off`, `scram`, `bye`) | says goodbye and flies back into the notch |

He never lingers: left alone for 12 seconds he flies home by himself, and after 45 seconds out he goes home whatever he is doing. Typing `pet` while he is out brings him over to the cursor. He talks only right after something you did to him. If he is out about a job, `go home` means "not now", like closing his card, and does not count as ignoring him; you can drag and pet him then too, and a click opens the job card as usual.

### Your own character

Without any pictures of your own he is the little orange dragon that ships with the app.

**Any picture can be him.** In **Settings → Advanced → Character**, click **Upload a picture…** and choose a PNG, JPEG, HEIC or GIF: a sticker, a drawing, a photo of your dog. Then:

- A transparent PNG is used as it is. A picture with a background (most photos and JPEGs) has its subject cut out, the same way as "Copy Subject" in Photos (macOS 14 and later); on macOS 13 only a plain one-colour background is removed. This happens on your Mac; nothing is sent anywhere.
- Empty space around it is trimmed, and he is made to move: a gentle bob while he sits, a wobble while he flies. An animated GIF is kept exactly as it is, because it already moves.
- **Pixel look** (tick it before uploading) makes him small and blocky like the dragon. Without it the picture stays smooth.
- Each upload is kept in `~/.consigliere/characters/` and shows as a thumbnail, with the dragon and any folder you set yourself. Click one to switch; right-click one you made to delete it.

(Status: builds, and the picture-making was tried on photos, a transparent sticker and pixel look; the settings page itself has not been clicked through on a Mac yet.)

**Drawn frames.** For a character drawn frame by frame, put your own sprite frames in `~/.consigliere/character/` (or the folder set in **Settings → Advanced → Character**, `character.folder`). Use art you made, or art you have the right to use. It stays on your Mac and never goes into the repo.

What the folder can hold, first match wins:

- **An animated GIF** called `idle.gif`, plus `fly.gif` if flying should look different. Any one GIF in the folder also works. A GIF plays at its own speed.
- **Numbered PNGs**: `idle_0.png`, `idle_1.png`, … and, if you like, `fly_0.png`, `fly_1.png`, …. They play at about two frames a second sitting and seven flying.
- Any other PNGs in the folder are used as the sitting frames.

What makes them look right:

- **A transparent background.** He is drawn in a window exactly his size, over whatever is on screen.
- **Small, square-ish pixel art.** He is shown `character.size` points tall (64 by default; **Settings → Advanced → Size in points**) and scaled without smoothing, so pixel art stays sharp.
- **Which way he faces.** The app assumes the pictures face right. If yours face left, switch on **The pictures face left** (`character.facesLeft`) so he turns the right way when he flies.

The pictures are loaded when Consigliere starts, and again when you change a character setting.

**A fedora for any GIF.** `scripts/hat.py` puts a pixel mafia fedora on every frame of an animated GIF, following the top of the head as it moves (it needs Pillow: `pip3 install pillow`):

```
python3 scripts/hat.py your-character.gif ~/.consigliere/character/idle.gif
```

If the hat sits too high or too low, change `SINK` in the script; `NUDGE_X` moves it sideways.

Settings: **Settings → Jobs** (the folded timing section, and **He may fly out of the notch**), **Settings → Advanced → Character**, or `character.size`, `character.roam` (off by default), `jobs.maxLevel` (0 to 3: how bold he may get), `jobs.roamMinutes`.

---

## 22. The diary

**Status:** not yet confirmed on a Mac

- `diary long day, good one` adds a line, with the time, to **one Apple Notes note per day** ("Consigliere diary · 11 Oct 2026").
- `diary` on its own opens today's.
- When you tell him **going** at bedtime, the day's jobs (done, skipped, still owed) are written into the same note. That is the whole record: no charts.

---

## 23. Music

**Status:** `play …` on Spotify confirmed in daily use · the player in the notch confirmed working with a real account (playlists, covers, songs, a song starting in 0.02 s), not yet in daily use · the click-wheel look seen on screen, not yet used · Apple Music not yet confirmed · lyrics tested (reading and choosing) and LRCLIB's answers checked by hand, not yet confirmed in the app

### The player in the notch

Your Spotify, inside the notch, without ever opening Spotify. Spotify itself runs hidden in the background.

**Open it:** type `music` in the box · tap **Shift twice** · right-click his head in the menu bar → **Music** · while music plays, click the little cover beside the notch. **Esc**, a click anywhere else, or the same again closes it; the music carries on.

It has two looks; **Settings → Music → "music" and ⇧ ⇧ open** chooses which one opens:

**The player** (the usual one). It opens on **what is playing and nothing else**, straight under the notch: the cover, the song, ♥, a progress bar you can click to jump, and ⏮ ▶︎ ⏭. Under the buttons, one row of six: **Recent, Playlists, Liked, Albums, Artists, Search**. Pressing one turns the same panel into that list; the row at the top (‹, the little cover, the song) takes you back. The cover is as large as the screen allows: the notch window can only be half the screen tall.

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

Where the words come from: **LRCLIB** (lrclib.net), a free, open lyrics database with no account and no key. Spotify's own lyrics are not used: apps can only reach them with your browser's login cookie, which breaks often and is against Spotify's rules. **What is sent:** the song's title, artist, album and length, over HTTPS, and only while the lyrics are showing. Nothing about you, no Spotify login, no cookies. Each song's words are then kept in `~/.consigliere/lyrics/` (one small file per song), so a song is only ever looked up once; "none found" is asked again after a week. Switch it all off with **Settings → Music → Lyrics in the player** (`music.lyrics`): the button goes and nothing is ever sent.

**Spotify stays out of sight.** It is started hidden, and kept that way whoever starts it: Consigliere, Spotify's own "open at login" setting, or Spotify relaunching after an update. Spotify likes to show its window while it loads, so for 20 seconds after it starts, any time it appears it is hidden again. When a song starts while Spotify is hidden, it is kept hidden for 5 seconds more, because Spotify sometimes pops up then. Type `spotify` in the box when you do want to see it: it opens normally and is left alone. Clicking it in the Dock works too, once its first 20 seconds have passed. Its icon stays in the Dock: macOS gives one app no way to remove another's. (Status: hiding at Consigliere's start confirmed; hiding on Spotify's own starts and during songs is new and not yet tried on a Mac.) When `play …` finds nothing, the notch says "Couldn't find … on Spotify" rather than opening Spotify's search page.

**The click-wheel player.** A small white player that hangs out of the notch, with menus like the classic ones. Choose it in **Settings → Music → "music" and ⇧ ⇧ open**. (A config from before December 2026 may also have an `ipod` entry, which always opens this one.)

| Do this | It does |
|---|---|
| drag around the wheel · two-finger scroll over the player · ↑ ↓ | moves through a list, with a click |
| the middle button · Return · Space | opens, or plays what is highlighted |
| **MENU** (top of the wheel) · ← · Delete | back one screen; on the main menu, closes it |
| ⏮ ⏭ ▶︎❙❙ on the wheel · → | previous, next, play or pause |
| on **Now Playing**: the wheel | volume |
| on **Now Playing**: the middle button, then the wheel | moves through the song; it jumps there when the wheel rests |

The main menu: **Now Playing, Recently Played, Playlists, Liked Songs, Artists, Shuffle Songs.** Inside a playlist or album, the first row is **Shuffle**.

**Beside the closed notch,** while music plays: the song's cover on the left and small moving bars on the right. The bars move with the song: Consigliere listens to Spotify's sound (only Spotify, only while they show) and turns it into four loudness numbers, bass on the left to treble on the right; nothing is recorded or kept. macOS asks once to let it "record audio from other apps"; say no and the bars keep a made-up movement. When you pause, they sink and fade for about a second before the black shrinks back. Click either to open the player. Switch it off with **Settings → Music → Show what's playing beside the notch** (`music.showBesideNotch`).

**Why it is fast:** Spotify is started hidden a few seconds after Consigliere starts (**Start Spotify hidden with Consigliere** in Settings → Music, or `music.startSpotifyHidden`). Your library is kept in `~/.consigliere/spotify-library.json` and refreshed in the background (at launch, every 15 minutes, and when the player opens if it is more than two minutes old), and the top covers are fetched at launch, so the player opens instantly. Playing goes straight to the Spotify app for everything (a song in its playlist, album or Liked Songs, or a whole playlist, album or artist), in about 0.3 seconds, with no internet involved. Spotify's Web API is only the fallback. Spotify announces every song change, so Now Playing follows along by itself.

**One limit:** Spotify does not let apps read its own made-for-you mixes (Discover Weekly, Daily Mix) song by song. They can be played, not browsed.

### Logging in (once)

Spotify makes every app use its own key, so you need your own free Spotify developer app. That is Spotify's rule, not Consigliere's: since February 2026 one app's key works for at most five people, and only companies can lift that limit, so a key built into Consigliere would fail for nearly everyone. It takes about two minutes, once, and Spotify asks for a Premium account.

**Settings → Music → Connect Spotify** walks you through it:

1. **Open Spotify** takes you to Spotify's Dashboard. Log in and click **Create app**.
2. Fill in the boxes as the card shows (each has a **Copy** button): App name `Consigliere`, App description `My Mac`, Redirect URI `http://127.0.0.1:8973/callback` (press **Add** after pasting). Tick the two terms boxes and press **Save**.
3. On your new app's page, copy the **Client ID** and paste it into the card.
4. Press **Connect**. Spotify opens in your browser; say yes. The card turns into one line: *Connected*.

Clicking **Log in to Spotify** in the player before this is set up opens the same card.

No password passes through Consigliere. What it keeps is a "refresh token", in the Keychain, never in a file. **Log out** forgets it and the saved library.

Without connecting, play, pause and skip still work. `play …` by name and the player need the connection. (A Client secret, under **Spotify, advanced**, only lets `play …` search while you are logged out; you do not need it.)

### From the box

| You say or type | What happens |
|---|---|
| `play slipknot` · `music deftones` · `play gym heavy` | plays it |
| `pause` (or `resume`) | pauses or carries on |
| `next` · `skip` | next song |
| `louder` · `quieter` · `volume up` | the Mac's volume, by a tenth |
| `volume 30` | the Mac's volume, out of 100 |

`play …` first takes off the words that only say how ("on spotify", "the song", "by"), then looks in **your own** playlists, artists, albums and songs (so `play gym heavy` finds your playlist), and only then searches Spotify, playing a result only if its name really matches. `play me some youtube` still opens YouTube.

**Apple Music**: set **Settings → Music → Music plays in** to Apple Music. It searches your library and plays the first match. No key needed; the notch player is for Spotify only.

The first time, macOS asks whether Consigliere may control Spotify (or Music). Say yes once. Consigliere asks a few seconds after it starts, not in the middle of playing something. If you said no, the player says so: **System Settings → Privacy & Security → Automation → Consigliere → Spotify**.

**If it does not play**, the player says why, and `cat ~/.consigliere/music.log` shows every step: each song played from the player with how long Spotify took, any refusal, and the last `play …` (never a key or token).

---

## Updating to a new version

**If you built it from source**, one command does everything: gets the newest code, makes the Xcode project, builds it, signs it, replaces the app in Applications and starts it.

```
~/Code/consigliere/scripts/install.sh
```

The first time takes a few minutes; after that about a minute. If you added your Apple ID in Xcode (Settings → Accounts), the app is signed the same way every time and macOS keeps its permissions between updates. Without it, macOS may ask for the microphone and the other permissions again after an update. A copy built this way does not check for updates by itself; the script is how it updates.

**If you downloaded it** from the Releases page, it checks once a day for a newer version and offers it in a small window (Sparkle), and **Check for Updates…** in the menu asks straight away. Every release since 2.0.0 carries the project's update signing key, so this is on in downloaded copies (`docs/RELEASING.md`). A copy built without a key leaves the updater off and has no menu item.

**Used Consigliere before 14 December 2026?** The app's internal name changed that day; it copies your keys and small settings across by itself, but macOS asks for some permissions once more. The list is under "The new identity" in [`DECISIONS.md`](DECISIONS.md#the-new-identity-14-december-2026).

New built-in commands are added to your config automatically the next time Consigliere starts after an update. If you deliberately deleted one in Settings, it stays deleted; only genuinely new commands get added. Built-in commands that have been retired are taken out of your config the same way.

---

## Ideas that are parked

Not planned, only kept so they are not lost: a calculator in the box (so sums never go to the AI), Look (drag a box on the screen and ask about it), finding saved things by meaning, a hook so your own scripts can make him announce things, cheat codes, a metronome, screenshots into the stash, running your own Shortcuts by name, a live football score in the notch, silent "idle" cards (a chord shape, a line of Python) in the closed notch, and live web search in Ask (Ollama's cloud has a web search API, but it takes several seconds).

- Hand a job to a 24/7 agent (ChatGPT, Claude): asked for by Adi 15 Dec 2026, next update; check what those products' APIs actually offer first.
- **Music from any player, for the next version** (Adi, 15 Dec 2026): show and control whatever is playing (Apple Music, a browser tab, any app) through the Mac's own Now Playing source, the way boring.notch does, so music works with no setup. The Spotify player and its Connect card stay as the extra.
- Notarisation and Homebrew: waiting until there are more apps to share the $99-a-year Apple developer account (Adi, 15 Dec 2026).
