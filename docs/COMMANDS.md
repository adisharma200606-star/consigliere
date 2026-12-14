# Your own commands

**Status:** built and tested in code (the brain's rules, and running real programs in a test); not yet tried in the running app.

A command is a small program you write yourself, in any language, that Consigliere runs when you type its name.
It prints something, and he shows it: one line, or a list to pick from. The idea is borrowed from Alfred
(the list it prints) and Raycast (a folder with a manifest and settings).

Everything lives in one folder: **`~/.consigliere/commands/`**. Nothing outside it can ever run.

## The quickest command: one file

1. Make the folder and the program:

   ```sh
   mkdir -p ~/.consigliere/commands
   cat > ~/.consigliere/commands/hello.sh <<'EOF'
   #!/bin/sh
   # Everything typed after the name arrives as separate arguments: "hello rome" gives $1 = rome.
   echo "Ciao, ${1:-amico}. It is $(date +%H:%M)."
   EOF
   chmod +x ~/.consigliere/commands/hello.sh
   ```

2. Quit Consigliere first (it rewrites `config.json` whenever a setting changes, which would undo a hand edit),
   then add an entry for it in `~/.consigliere/config.json`, in the `catalog` list:

   ```json
   { "name": "hello", "aliases": ["ciao"], "kind": "script", "target": "hello.sh", "takesWords": true }
   ```

   `target` is the file's name inside the commands folder. `takesWords` lets you type words after the name.

3. Open Consigliere again, type `hello rome`, Enter. He says *Ciao, rome. It is 21:04.*
   (In Settings → Things it shows as "Something built in" with the target `script:hello.sh`; leave that as it is.)


## What the program can print

- **Plain text.** The first line that is not blank becomes his line in the notch (cut at 200 characters).
- **A list**, in Alfred's format. He shows the rows on the "which one?" screen; picking a row opens it if
  `arg` is a web address, and otherwise copies `arg` to the clipboard.

  ```json
  {"items": [
    {"title": "Sunny, 22°C", "subtitle": "Rome, now", "arg": "https://wttr.in/rome"},
    {"title": "Rain at 18:00", "subtitle": "take an umbrella"}
  ]}
  ```

  `subtitle` and `arg` are optional (`arg` defaults to the title). At most 20 rows are shown.
- **Nothing.** He just says one of his usual lines.

If the program fails (it exits with an error), he shows the first line of what it complained about,
like *Weather: curl: could not resolve host*. If it runs longer than **5 seconds** it is stopped, and he
says so. While it runs, the notch never freezes: the program runs in the background.

## A command with settings: a folder with `manifest.json`

For anything bigger, give the command its own folder. Consigliere finds these by itself at launch; no
config entry is needed.

```
~/.consigliere/commands/weather/
    manifest.json
    weather.sh
```

```json
{
  "name": "Weather",
  "aliases": ["w"],
  "takesWords": true,
  "mode": "list",
  "run": "weather.sh",
  "preferences": [
    { "key": "city",   "title": "City",      "type": "text",     "default": "Rome" },
    { "key": "token",  "title": "API token", "type": "password" },
    { "key": "metric", "title": "Celsius",   "type": "checkbox", "default": true }
  ]
}
```

| Field | Meaning |
|---|---|
| `name` | what you type (matched in lower case; shown as written) |
| `aliases` | other names that work too |
| `takesWords` | `true` lets you type words after the name; they become arguments |
| `mode` | `"list"` shows a list when the program prints one; `"no-view"` (the default) only ever shows a line |
| `run` | the program, inside this folder |
| `preferences` | settings the program needs: `key`, `title`, `type` (`text`, `password` or `checkbox`) and `default` |

Each preference reaches the program as an environment variable: `CONSIGLIERE_PREF_` and the key in capitals.
So `weather.sh` reads `$CONSIGLIERE_PREF_CITY`, `$CONSIGLIERE_PREF_TOKEN` and `$CONSIGLIERE_PREF_METRIC`
(a checkbox is `true` or `false`). Text and checkbox values are kept in `~/.consigliere/command-preferences.json`;
**passwords are kept in the Mac's Keychain**, never in a file. (A settings page for these is coming; until
then a value can be set in that file by hand, `{"weather": {"city": "Milan"}}`, and passwords take their default.)

If a manifest has a mistake, the command is left out and the reason is written to Console.app, for example
*commands/weather/manifest.json: "run" is missing*.

```sh
#!/bin/sh
# weather.sh: a list of one row, from wttr.in. Words typed after "weather" replace the city.
city="${*:-$CONSIGLIERE_PREF_CITY}"
now=$(curl -s --max-time 4 "https://wttr.in/${city}?format=%C,+%t") || exit 1
printf '{"items":[{"title":"%s","subtitle":"%s","arg":"https://wttr.in/%s"}]}\n' "$now" "$city" "$city"
```

## How it runs, and why it is safe

- **No shell.** The program is started directly. The words you type are handed over as separate
  arguments, so nothing you type can be read as a shell command.
- **Only the commands folder.** Before anything runs, the path is resolved (symbolic links and `..`
  included) and must still be inside `~/.consigliere/commands/`. A link pointing out of it is refused.
- **Where it runs.** A single-file command runs with the commands folder as its working folder; a
  manifest command runs in its own folder, next to its files.
- **What it sees.** The same environment as Consigliere, with `/opt/homebrew/bin` and `/usr/local/bin`
  added to `PATH` (an app started from the Dock gets only the system folders), plus its preferences.
- **Limits.** 5 seconds; only the first 256 KB it prints are read, and only the first 20,000 characters
  of that are looked at.
- **Never a job starter.** Like the built-in tools, a command is never what "start it" opens for a job.

## For whoever changes this

The rules are written once in `reference-js/scripts.js` (with `core.plan` making the `runScript` plan) and
ported to `Sources/ConsigliereCore/Scripts.swift` and `CommandManifest.swift`; `fixtures/scripts.json` keeps
them in step. The app side is `App/Consigliere/Tools/ScriptTool.swift` (what he shows),
`Commands/ScriptRunner.swift` (the `Process`) and `Commands/CommandLibrary.swift` (finding manifests,
preferences, the Keychain).
