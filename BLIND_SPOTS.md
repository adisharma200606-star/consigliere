# Blind spots

Everything in here is a guess that could not be checked without a Mac. Each one says **where** it is in the code, **what** was assumed, and **what to try** if it turns out wrong. When you confirm or fix one, delete it from this file, so the file always shows what is still unknown.

The honest headline: **the app runs on Adi's MacBook** (25 September 2026: the notch opens, typing works, `yt` opens YouTube). The first-round guesses below that have not been reported as wrong are still unconfirmed one by one. Section D holds the second round, which compiles but has not been tried.

Earlier headline, kept for history: On 24 September 2026 GitHub's macOS runner (Xcode 16.4, Swift 6.1.2) ran `swift test` (41 tests, all pass) and built the app with no warnings in its own code. Everything below is about what happens when it *runs*.

---

## A. Compile time: resolved

The whole section that used to be here is gone: the first cloud build compiled everything. Two facts from that build worth keeping:

- Resources land at the top of the app bundle (`Consigliere.app/Contents/Resources/open.wav`, `lines.json`), which is where `SoundPlayer` and `Brain` look first.
- The build had one warning, from Apple's tooling about AppIntents metadata. It is harmless and not from this code.

## B. Things likely to misbehave at run time

### The notch window

| # | Where | Assumed | If wrong |
|---|---|---|---|
| B1 | `NotchController.open` | DynamicNotchKit's panel is a non-activating panel that `canBecomeKey`, so calling `makeKey()` lets you type without Consigliere stealing focus from the app you were in. | If typing does nothing: call `NSApp.activate(ignoringOtherApps: true)` just before `window.makeKey()`. If the text field still is not focused, check `focusToken` reaches `InputScreen` and try `DispatchQueue.main.asyncAfter(0.05)` before setting `focused = true`. **This is the single most important thing to get right.** |
| B2 | same | The window exists within a few milliseconds of `expand()` being called, so the loop that waits for it takes the keyboard almost at once. The first one or two keystrokes may still reach the previous app. | Measure. If keys are lost, make the panel key earlier by creating it ahead of time, which needs a small change in the vendored library. |
| B3 | `NotchSensor.swift` | A borderless panel placed over the physical notch, at window level *main menu + 3*, receives clicks and drags there. A fill of 1% opacity is enough for macOS not to pass clicks through. | If clicks do nothing: raise the level (try `.statusBar`, then `.popUpMenu`), and check the frame with a visible colour. If drags are not accepted, confirm `registerForDraggedTypes` ran and try `.screenSaver` level. |
| B4 | `NotchSensor.place` | The sensor is only created on a screen that has a notch. On an external monitor there is none: no click-to-pull and no drop target there. | By design. On those screens, type `bored` to pull, and use the save hotkey to save. |
| B5 | `App/Vendor/…/NotchContentView.swift` | Three coloured `.shadow` layers on the masked notch shape draw the Aurora glow, and fade with the open and close animation. | If the glow is clipped or missing, check the panel is large enough (it is half the screen) and try a smaller radius. If it looks heavy, lower the opacities in the patch or `glowStrength`. |
| B6 | `Views/NotchRootView.swift` | The expanded notch sizes itself to its content (`fixedSize`), so switching screens resizes it with the spring. | If switching screens jumps or clips, give each screen a fixed height, or wrap the switch in `.transition(.opacity)`. |
| B7 | `NotchController.close` | While a timer runs, closing goes to the *compact* state, which shows a dot on the left of the notch and the time on the right. | If compact mode looks wrong or flickers, set `skipIntermediateHides` to `false`, or show the timer only when the notch is opened. |

### Opening things

| # | Where | Assumed | If wrong |
|---|---|---|---|
| B8a | `Opener.openLink` | `NSWorkspace.open([url], withApplicationAt:)` with Search's app (found by bundle identifier `com.officecommun.search`) opens the address in a new tab of the running Search and brings it forward, as fast as Brave did. `/Applications/Search.app.old` has the same identifier but is not an .app, so macOS ignores it (checked 24 Nov 2026: Launch Services knows only `/Applications/Search.app`). | If the page opens in another browser, check `browser` in the config. If it is slow, time it against `open -b com.officecommun.search <url>`. |
| B8 | `Opener.openInBrave` (only while `browser` is Brave) | Starting Brave's program file with `--profile-directory=… <address>` while Brave is already running hands the address to the running Brave in that profile, and the new process exits. This is standard Chromium behaviour. | If it opens a second Brave, or the wrong profile: confirm the folder names (DAY_ONE step 6). As a fallback use `open -na "Brave Browser" --args --profile-directory=… <address>`. |
| B9 | `defaults/catalog.json` | Bundle identifiers: `net.whatsapp.WhatsApp`, `com.spotify.client`, `com.valvesoftware.steam`, `com.microsoft.VSCode`. | For any app that will not open: `osascript -e 'id of app "WhatsApp"'` prints the real one. Fix it in settings. |
| B10 | whole app | The target is under 1.5 seconds from Enter to the page being open. Never measured. | Time it. The brain takes well under a millisecond; any delay is in launching Brave. |

### The front tab, Notes, Reminders

| # | Where | Assumed | If wrong |
|---|---|---|---|
| B11a | `TabGrabber.swift` | Search answers `URL of current tab of front window` and `name of …` (its scripting dictionary, `Search.sdef`, says so), addressed as `application id "com.officecommun.search"`. macOS asks once for permission to control Search. | Run the script by hand in Script Editor. Check System Settings → Privacy & Security → Automation → Consigliere → Search. |
| B11 | `TabGrabber.swift` | Brave answers the same AppleScript as Chrome (`URL of active tab of front window`, `title of …`), under the name "Brave Browser". macOS asks once for permission to control it. | If it returns nothing, run the script by hand in Script Editor to see the real error. Check System Settings → Privacy & Security → Automation. |
| B12 | `CaptureWriter.makeNote` | `make new note with properties {body:"…"}` works with HTML in the body, in the default account. `show fresh` brings a new empty note forward. | Test in Script Editor. Some setups need `tell account "iCloud"`. |
| B13 | `CaptureWriter.makeReminder` | `requestFullAccessToReminders` on macOS 14 and later, the older call before that. `defaultCalendarForNewReminders()` is not nil. An `EKAlarm` with an absolute date is what makes the iPhone notify. | If saving fails with no calendar, the Mac has no Reminders account yet: open Reminders once. |
| B13a | `CalendarBridge.swift` | `requestFullAccessToEvents` on macOS 14 and later, the older `requestAccess(to: .event)` before that, with `NSCalendarsFullAccessUsageDescription` in the plist. `defaultCalendarForNewEvents` is the Google calendar if Calendar's default is set to it. `store.events(matching:)` returns Google's events once its Calendars switch is on. An `EKAlarm(relativeOffset:)` is what makes Calendar alert. Never compiled. | No permission prompt: System Settings, Privacy, Calendars, and look for Consigliere (the bundle id is still `com.adi.brochacho`). Event saved but missing from Google: the default calendar is iCloud or "On My Mac", fix it in Calendar, Settings, General. Empty agenda: give `predicateForEvents` the list `store.calendars(for: .event)` instead of nil. |

### Voice, sound, ears

| # | Where | Assumed | If wrong |
|---|---|---|---|
| B14 | `Mouth.pickVoice` | At least one Italian voice ("Alice") is installed on a fresh Mac, and `quality.rawValue` orders voices from worst to best. | If he speaks with the default English voice, download an Italian voice (DAY_ONE step 7). |
| B15 | `Mouth.say` | The config's speed (1.0 = normal) maps onto AVSpeech's scale by multiplying the default rate. | If he is too fast or slow, change `theme.voice.rate`; if the mapping is badly off, adjust the formula. |
| B16 | `Ears.swift` | `en-IN` is a supported speech language, ideally on-device. If it is not on-device, macOS sends audio to Apple for recognition. | The settings could show `ears.isOnDevice`; it does not yet. Try `en-US` or `en-GB` in settings if recognition is poor. |
| B17 | `Ears.swift`, `MicTuner.swift` | Each makes a fresh `MicStream` (an `AVCaptureSession`) per listen and throws it away after. They are never meant to run at once (opening the box stops the tuner). | If the microphone fails to start after using the other one, keep one session and swap who receives the sound. |
| B17a | `Microphone.swift` | Naming the device up front on an `AVCaptureSession` never opens the default microphone, so Bluetooth headphones stay in full-quality stereo. Replaced the `AVAudioEngine` version on 6 Dec 2026: Adi heard audio go bad the instant he held right Option, and his default input was an "Aggregate Device" (Audio MIDI Setup), which the old Bluetooth-only check skipped. Checked 6 Dec 2026 that it picks "MacBook Pro Microphone" on his Mac; not yet checked by listening. | If music still turns muffled, check in Audio MIDI Setup that nothing else (the aggregate device) includes the headphones, and look for "no microphone could be opened" in Console. |
| B17b | `Microphone.swift` | A capture session starts within about a tenth of a second of holding the key, quick enough that the first word is not cut off. With the lid closed (an HDMI screen) the built-in microphone may hear nothing. | If the first word goes missing, start the session as soon as right Option goes down rather than after the hold. If talking fails with the lid closed, use the default microphone when the built-in one is unavailable. |
| B17c | `ClockTimer.swift` | `shortcuts run "Consigliere Timer" --input-path <file holding "600">` hands the shortcut the number, *Get Numbers from Input* reads it from the file, and *Start Timer* takes it as seconds. Confirmed on Adi's Mac 6 Dec 2026: the timer appeared in the menu bar; 0.36 s per run once warm, about 6 s the very first time. His Mac's Shortcuts offers only *Start Timer* from Clock (no cancel), so there is no stop shortcut. | Run the Terminal test in GUIDE section 8. If no timer appears, try *Get Text from Input* before *Get Numbers*, or pass minutes. A failed run falls back to Consigliere's own timer, so it never does nothing. |
| B17d | `Music/*`, `Views/MusicScreen.swift`, `Views/WheelScreen.swift` | Checked on Adi's Mac on 9 Dec 2026 with his account: login, library, covers, playlist contents (via `/playlists/{id}/items`; `/tracks` is kept as a fallback), playing a song from the player (0.02 s), and the app playing a whole playlist, an artist, and Liked Songs (`spotify:user:<id>:collection`) by AppleScript. Still guesses: that `NSAppleScript` on one background queue stays reliable; that the scroll monitor turns the wheel the right way round on every trackpad setting; that the small form beside the notch does not crowd his menu bar. | If a song will not play, `music.log` says which path refused and how long it took. If the wheel turns backwards, flip the sign in `NotchController`'s scroll monitor. If the closed form crowds the menu bar, switch `music.showBesideNotch` off. |
| B17e | `Music/LyricsFinder.swift`, `LyricsPanel` in `Views/MusicScreen.swift` | Lyrics (11 Dec 2026). Checked: the reading of timed lines and the choosing between answers (tests), and LRCLIB's real replies by hand (200 with `syncedLyrics`, 404 when unknown, about 0.5 s). Guesses: that the line lit up keeps pace with the singing (it counts on from Spotify's last report, plus a 0.25 s lead); that the scroll stays smooth with long songs; that Spotify's titles match LRCLIB's often enough. | If the words run early or late, change `LyricsPanel.lead`. If many songs say "No lyrics", look in `music.log` for the lyrics lines and add the extra words Spotify puts in titles to `cleanTitle` in `reference-js/lyrics.js` first. |
| B17b | `AskClient.send`, `Smart.requestBody` | **Historical (Claude, until 24 Nov 2026; see B20 for Ollama).** Claude Haiku 5.5 accepts `output_config` (`effort` and a `json_schema` format) with the `anthropic-version: 2023-06-01` header the app already sends, and replies with the JSON as a `text` block. Written 15 Nov 2026 from the API reference, never yet sent: there was no key on the Mac. | If Ask or smart jobs fail, Console shows "smart jobs did not work: Claude said no: …" with the API's own reason. A complaint about `output_config` or `effort`: set `ask.effort` to empty first; about the version: try `anthropic-version: 2026-10-21`. |
| B17c | `JobsScreen` (the "⋯" menu), `Brain.showMenuBarIcon`, `SettingsGear` | A SwiftUI `Menu` opens normally from inside the notch's non-activating panel, and the menu bar icon is visible. Written 15 Nov 2026 because right-clicks on the notch were being swallowed (the notch library's window sits over `NotchSensor` while his head shows). | If "⋯" does nothing, replace it with a Button that pops an `NSMenu` (as `NotchSensor.showMenu` does). If the menu bar icon is missing, the menu bar may be full: macOS hides icons that would sit behind the notch. Quit an icon or two, or use the gear in the open notch. |
| B18 | `MicTuner.swift` | The tap delivers buffers near the requested 2048 frames, and detecting a 4096-sample window takes a few milliseconds in a release build. In a **debug** build it may be several times slower. | If the needle lags in debug, that is expected; test the tuner in a release build before worrying. |
| B19 | `SoundPlayer.play` | Trackpad taps only happen on a Force Touch trackpad with a finger on it. | Nothing to fix. |

### Ask

| # | Where | Assumed | If wrong |
|---|---|---|---|
| B20 | `AskClient.send`, `Ask.requestBody`, `Smart.requestBody` | Ollama's cloud answers Claude's request format at POST `https://ollama.com/v1/messages`, with headers `authorization: Bearer <key>` (it refuses `x-api-key` alone), `anthropic-version: 2023-06-01`, `content-type: application/json`; body `model`, `max_tokens`, `system` (a plain string), `messages`, and `output_config.effort` only when set. The reply has `content[].text` and `usage.input_tokens` / `output_tokens`. Checked against docs.ollama.com/api/anthropic-compatibility on 24 Nov 2026; never yet sent, there was no Ollama key. Cloud models do not take structured outputs, so smart jobs asks for its JSON in words (`Smart.rules`) and `Smart.readReply` reads it out of a fence or a sentence. | The notch shows "Ollama said no: …" with Ollama's reason. If it complains about the model, list the real names with `curl https://ollama.com/api/tags`. If smart jobs fills nothing, the model may be answering in prose: try another model (`gpt-oss:120b`). |
| B21 | `Config.swift`, `AskConfig` | `gemma4:31b` is on Ollama's cloud (it was in `api/tags` on 24 Nov 2026) and answers in a second or two. Prices are 0 because Ollama is paid by the month. | Change `ask.model` in settings. |
| B22 | `AskClient.Keychain` | A generic-password Keychain item works for an unsandboxed, locally signed app. With ad-hoc signing macOS may ask for the login password on each rebuild. | Sign with your Personal Team (DAY_ONE step 4). |

### Files

| # | Where | Assumed | If wrong |
|---|---|---|---|
| B23 | `Stores.swift`, `stashFile` | iCloud Drive is at `~/Library/Mobile Documents/com~apple~CloudDocs`. | If the stash is not syncing, check that folder exists; otherwise the stash quietly lives in `~/.consigliere`. |
| B24 | `Stores.swift`, `phoneFolder` | The Shortcuts app's iCloud folder is `~/Library/Mobile Documents/iCloud~is~workflow~my~workflows/Documents`. | After building the iPhone shortcuts, find `phone-inbox.txt` in Finder, get its real path, and correct the constant. |

### Hotkeys

| # | Where | Assumed | If wrong |
|---|---|---|---|
| B25 | `Config.swift`, `Hotkeys` | ⌥Space, ⌃⌥Space, ⌃⌥S and ⌃⌥M are free. ⌥Space can clash with input-source switching or another launcher. | Change them in settings. A hotkey needs a normal key at the end; a modifier alone cannot be registered. |
| B26 | `Brain.startTalking` | Holding the talk hotkey sends one key-down and, on release, one key-up (HotKey library, Carbon events). Key repeat does not re-trigger key-down. | If it re-triggers, `startTalking` already ignores calls while listening. |

## C. Known gaps (not guesses: simply not built)

- Ask answers arrive all at once, not word by word as in the phone prototype.
- The settings window cannot edit custom tunings or lines; those are edited in `config.json` and `lines.json`.
- Changing a hotkey takes effect on **Save**, without a restart, but has not been tested.
- The iPhone shortcuts (`docs/IPHONE.md`) have never been built on a phone.
- There is no app icon.

## D. Round two (25 September 2026): compiles, not yet tried on the Mac

| # | Where | Assumed | If wrong |
|---|---|---|---|
| D1 | `App/Consigliere/ScreenRotator.swift`, `App/RotationBridge/.../RotationBridge.m` | **History.** 26 Sep: `180` matched nothing because `config.json` never gained built-ins added after first launch; fixed by `CatalogMigration`, and flip then worked with only the built-in screen. 9 Oct: Adi found it fails *every time an HDMI screen is connected*. Cause not observed directly (no log from that state), so the fix covers every likely one at once: (1) the old code trusted the private call's "fine" and never checked; now each attempt is verified against `CGDisplayRotation`, which macOS keeps honest, and the next way is tried if the screen did not move: a fresh `MPDisplay`, then the `MPDisplay` from MonitorPanel's own `MPDisplayMgr` (how System Settings gets it, the likeliest to respect a multi-screen setup), then legacy IOKit; (2) mirroring: the pair's settings belong to the primary, so the primary is tried too, and undone if it turns only the HDMI screen; (3) lid closed: a built-in screen that is neither active nor mirrored is skipped; (4) the box stays on the laptop screen when flipped, instead of jumping to the HDMI screen. Each attempt writes `~/.consigliere/flip.log`. **Assumed, unverified:** that `MPDisplayMgr` answers `displayWithID:` or `displays`, and that a plain `alloc/init` of it is safe (every call is guarded, so if not, that way just reports "does not know this screen"). | If `180` still fails with HDMI in, the notch line says which case it hit; `cat ~/.consigliere/flip.log` shows every attempt and what macOS reported. That file is all Claude needs to fix the next step. |
| D2 | same | After rotating, macOS does not ask for confirmation (System Settings does, but that is its own separate dialog, not part of this API). | If a "Keep this rotation?" dialog appears and reverts after a few seconds, click Keep, and tell Claude. |
| D3 | `NotchController.close`, DynamicNotchKit | While the screen is upside down, `NSScreen.auxiliaryTopLeftArea` is nil, so the notch is treated as absent: the box appears as a floating pill and the timer has no compact form. | If the notch *is* still reported, the box will draw at the top as usual, which is fine. |
| D4 | `Views/NotchRootView.swift` | The time shown beside the closed notch receives clicks (DynamicNotchKit's window does not ignore mouse events, and the text has a hit area). | If clicking the time does nothing, type `timer` to open the timer screen, and look at the compact views' `contentShape`. |
| D5 | `CaptureWriter.makeNote` | `make new note` returns the note, and `id of` it is a string like `x-coredata://…` that `show note id "…"` accepts later. | If clicking a note in the glance only opens Notes, the id is empty or not accepted; the fallback already opens Notes. |
| D6 | `CaptureWriter.upcomingReminders` | `predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)` returns undone reminders from every list, with or without a date. | If the glance is empty but Reminders is not, try passing `store.calendars(for: .reminder)` as the calendars. |
| D7 | `AppIndex.swift` | Scanning /Applications (and one level down), Utilities, /System/Applications and ~/Applications finds the apps, and `FileManager.displayName` gives their proper names. Apps from the Mac App Store and Steam's own app are in /Applications. | If an app is missing, add it in settings with **Add an app**. Steam *games* live elsewhere and are not scanned. |
| D8 | `Brain.searchable` | Matching against a few hundred installed apps as well as the catalog stays instant (the matcher is a few microseconds per name). | If typing feels slower, measure `Matcher.match`; the installed list can be matched only when the catalog has no strong result. |
| D9 | `TutorialWindow.swift` | A borderless-looking titled window with a black background shows once, 1.5 s after the first launch, without fighting the permission prompts. | If it appears behind the prompts, raise the delay. It remembers it was seen in the user defaults key `brochacho.tutorialSeen.v1`. |
| D10 | `scripts/install.sh` | `security find-identity -v -p codesigning` lists an "Apple Development" certificate once an Apple ID is added in Xcode, and signing with it keeps macOS permissions across updates. On the cloud Mac it builds and signs ad hoc correctly. | If permissions are asked again after every update, check the script printed "Signed as: Apple Development…". |
| D11 | `Theme.swift`, vendored `NotchView.swift` | The Nocturne look: `HelveticaNeue-Thin` exists on macOS; the bundled mono font registers at launch; the grain tiles at 6% without costing noticeable battery; the rim line sits exactly on the notch's bottom edge. | If a label shows in the system font, the font did not register (check the log for "font … is missing"). If the rim floats above the edge, move it in the vendored `NotchView.swift`. If the grain is too visible or not visible, change `theme.look.grain`. |

## E. Round three (11 October 2026): version 2, compiles, not yet tried on the Mac

Confirmed on 11 October and removed from the table: music by name. `play arctic monkeys` searches Spotify and plays the artist's top song in the artist's context. What it took: AppleScript on the main thread, a song address rather than an artist address, and a correctly pasted client secret (a wrong one now says so in the notch; each attempt is in `~/.consigliere/music.log`).

| # | Where | Assumed | If wrong |
|---|---|---|---|
| E1 | `Character/Roamer.swift` | A borderless non-activating panel at *main menu + 1*, moved with `setFrame` 30 times a second, stays above ordinary windows (and full-screen apps, via `.fullScreenAuxiliary`) and below the notch. Clicks on him reach `ClickCatcher` without Consigliere stealing focus. | If he is hidden behind windows, raise the level to `.statusBar`. If clicks do nothing, try `.popUpMenu` level, and check `acceptsFirstMouse`. If the motion stutters or the fan spins, lower the rate to 20 a second. |
| E2 | `Character/JobCard.swift` | SwiftUI buttons in a non-key panel answer the first click because the hosting view `acceptsFirstMouse`. | If the first click only "wakes" the card, call `panel.makeKey()` after showing it. |
| E3 | `FocusFilter.swift` | macOS finds the `SetFocusFilterIntent` in an unsandboxed, locally signed app installed in /Applications, lists it under Focus filters, and calls `perform()` in the running app when the Focus turns on (with the switch) and off (with the default, false). | If Consigliere is not in the Focus filters list, rebuild with the app in /Applications and log out and in. Fallback: type `quiet`, or switch off **He may fly out** in settings. If he stays in after the Focus ends, the "off" call did not arrive; `defaults delete com.adi.brochacho brochacho.focusQuiet` resets it. |
| E4 | `Brain.checkJobs` | `CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: ~0)` gives seconds since any key press or mouse move, with no permission prompt. | If he never comes out, log `idle`; if it is always huge, try `.hidSystemState`. |
| E6 | `defaults/catalog.json` | Books' bundle identifier is `com.apple.iBooksX`. | `osascript -e 'id of app "Books"'` prints the real one; the opener also finds it by name. |
| E7 | `CaptureWriter.appendToDiary` | `set body of theNote to (body of theNote) & "<div>…</div>"` appends without disturbing the note, and a note whose id no longer exists makes `note id` fail inside `try`, so a fresh note is made. | Test in Script Editor. If the note's title is not "Consigliere diary · …", the first `<h1>` did not become the title; make it a plain first line. |
| E8 | `Character/CharacterSprite.swift` | `Image(nsImage:).interpolation(.none)` keeps pixel art sharp at 64 points and larger. | If he looks blurry, scale the PNGs up yourself (whole multiples) before dropping them in. |
| E9 | `NotchController.close`, vendored DynamicNotchKit | The compact form beside the closed notch can show his head (when a job waits and he is held in) as well as the timer. | If the head never shows, the compact form is only used while a timer runs; open the list with `jobs` instead. |
| E10 | `Brain.showJobs(byItself:)` | The once-a-day list opens without taking the keyboard, and a click on its add line makes the notch window key so typing goes there. | If clicking the line does not let you type, type `jobs` instead (that takes the keyboard). The fix is to make the window key on click in the vendored panel. |
| E11 | `Views/JobsScreen.swift` | The pixel explosion (bits up to 40 points out from the box) is drawn even beyond the row; the notch's shape may clip the part outside the list. A right-click menu (`contextMenu`) works inside the notch window. | If the explosion is cut off, shorten the distances in `PixelBoom.bits`. If right-click does nothing, tick-and-untick still works; delete needs another way in. |
| E12 | `Character/CharacterSprite.swift` | `NSBitmapImageRep` gives every frame of an animated GIF through `.currentFrame`, with `.currentFrameDuration`. | If the GIF shows one still frame, split it into PNGs (`idle_0.png`…) instead. |
| E13 | `Character/Roamer.swift` (`ClickCatcher`) | The window around him is transparent outside his body, so clicks there fall through to the app underneath; mouse-moved events arrive over his body without the window being key (`acceptsMouseMovedEvents`, an `.activeAlways` tracking area), which is what petting needs; `mouseDragged` keeps arriving while he is dragged even though the window moves under the cursor. | If clicks near him are swallowed, shrink the margin in `layout()`. If petting never makes hearts, log in `mouseMoved`. If dragging stutters or drops him, move the window from the drag delta instead of the absolute mouse position. |


## F. Text replacement in Brave (4 November 2026): works on Adi's Mac

Confirmed working in Brave on 4 November 2026. Kept below in case a macOS or Brave update breaks it.

| # | Where | Assumed | If it is wrong |
|---|---|---|---|
| F1 | `TextReplacer` (in `HotkeyCenter.swift`) | `NSEvent.addGlobalMonitorForEvents(matching: .keyDown)` delivers Brave's keys once Accessibility is granted, without Input Monitoring as well. | If the log says "permission granted" but nothing fires, also switch Consigliere on in Privacy & Security → Input Monitoring. |
| F2 | same | Backspaces and `keyboardSetUnicodeString` key events posted at the HID tap reach a Brave text box, 16 UTF-16 units per event, 3 ms apart. | If letters go missing, lower the chunk to 1 and raise the gap to 8 ms; if the backspaces eat too much, raise the 40 ms wait before them. |
| F3 | `TextReplacer.readDatabase` | `/usr/bin/sqlite3 -readonly -json ~/Library/KeyboardServices/TextReplacements.db` can be read by a non-sandboxed app with no Full Disk Access, and the table is `ZTEXTREPLACEMENTENTRY` with `ZSHORTCUT`, `ZPHRASE`, `ZWASDELETED`. | The log shows "System Settings: 0". Put shortcuts under `textReplacement.extra`, or give Consigliere Full Disk Access. |
| F4 | same | Our own synthetic keys come back through the global monitor carrying `eventSourceUserData` = the marker, so they are ignored. The `injecting` flag covers it either way. | If a phrase that contains a shortcut expands again, check the marker. |
