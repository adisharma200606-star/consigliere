# Releasing Consigliere

How a version of Consigliere gets from this repo to someone else's Mac, and how it keeps itself up to date there.
Your own Mac does not need any of this: `scripts/install.sh` still builds and installs from the code, as before.

## The short version

```bash
git tag v2.0.0
git push origin v2.0.0
```

Wait for the **release** run under the repo's Actions tab to go green (about ten minutes). A new release appears on
the Releases page with four files:

| File | For |
|---|---|
| `Consigliere-2.0.0.dmg` | people downloading by hand: open it, drag the app to Applications |
| `Consigliere-2.0.0.zip` | Sparkle, the updater inside the app: this is what it downloads |
| `appcast.xml` | Sparkle again: the little "newest version is 2.0.0, here is the zip and its signature" file |
| `SHA256SUMS.txt` | anyone who wants to check the download was not changed on the way |

Push the tag only from a commit on `main` whose **ci** run is green. A tag with a dash (`v2.1.0-beta`) becomes a
pre-release: it is published, but the "latest" link, and so the updater, stay on the last proper release.

## What the release run does

`.github/workflows/release.yml`, on GitHub's cloud Mac:

1. Works out the numbers. The version people see (`CFBundleShortVersionString`) is the tag without the `v`. The build
   number (`CFBundleVersion`) is the number of commits so far. Sparkle compares build numbers to decide what is newer,
   and `install.sh` uses the same count, so your own copy never mistakes a release of older code for an update.
2. Runs `swift test`.
3. `scripts/release/package.sh`: makes the Xcode project with XcodeGen, builds Release, signs it ad hoc, packs the zip
   (with `ditto`, which keeps the signature intact) and the disk image (with `hdiutil`).
4. `scripts/release/appcast.sh`: signs the zip with the Sparkle private key, checks that signature against the public
   key inside the built app (exactly the check people's Macs will do), and writes `appcast.xml`.
5. Writes the checksums and publishes the GitHub Release with `gh release create`.

You can try steps 3 and 4 on your Mac without publishing anything: `scripts/release/package.sh 2.0.0` puts the files in
a folder under `/tmp` and prints where.

## One-time setup: the update key

Sparkle will only install an update that is signed with your private key. The matching public key is baked into the
app, so a copy of Consigliere trusts only files you signed. Until this setup is done, releases still work (the dmg and
zip are published) but they have no `appcast.xml`, and the updater inside the app stays switched off.

1. **Make the key pair.** Build once with `scripts/install.sh`, then run Sparkle's key tool, which came with it:

   ```bash
   ~/Code/consigliere/App/build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys
   ```

   It saves the private key in your login Keychain and prints a line like `<string>pFn8…=</string>`. That string is
   the public key.

2. **Put the public key in the app.** In `App/project.yml`, replace `REPLACE_WITH_SPARKLE_PUBLIC_KEY` with it.
   Commit and push. (The public key is not a secret; it is meant to be seen.)

3. **Give GitHub the private key.** Export it to a file, store it as a repository secret, and delete the file:

   ```bash
   cd ~/Code/consigliere
   App/build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys -x /tmp/sparkle_key.txt
   gh secret set SPARKLE_PRIVATE_KEY < /tmp/sparkle_key.txt     # gh must be logged in as the repo's owner
   rm -P /tmp/sparkle_key.txt
   ```

4. **Keep a backup** of the private key somewhere safe (a password manager). It also stays in your Keychain. If it is
   lost, copies already out there can never be updated again: they only trust that one key, and with no paid Apple
   account there is no second way to prove an update is yours. People would have to download the dmg by hand once.

The release run refuses to go on if only one half is set up (the secret without the public key, or the other way
round), or if the two halves are not a pair, because any of those would publish updates every Mac refuses.

## What people see

- **First download.** The dmg is not notarised (that needs Apple's paid developer account), so macOS says it cannot
  check the app and refuses to open it. On macOS 15 and later, right-click → **Open** no longer gets past this.
  Instead they try to open it once, then go to **System Settings → Privacy & Security**, click **Open Anyway** beside
  the message about Consigliere, and confirm. Or they run
  `xattr -dr com.apple.quarantine /Applications/Consigliere.app`. The README and every release page should say so.
- **After that.** Once a day the app quietly reads `appcast.xml`. If there is a newer version, Sparkle shows its own
  small window ("A new version of Consigliere is available") with the release notes link and an **Install Update**
  button. It does not steal the keyboard: the app tells Sparkle it lives in the menu bar, so the window waits behind
  until looked at. **Check for Updates…** in his right-click menu asks straight away.
- **Your own copy.** `install.sh` switches the daily check off in the copy it builds, because you update by running
  the script. If you ever click **Check for Updates…** and install a release over it, nothing breaks, but it replaces
  your Apple Development signature with an ad hoc one (see below); running `install.sh` again puts yours back.

A note on the product rules: the update window is the one thing besides a due job that can appear without being
asked for. It shows only when there is something to install, and never speaks. If that is too much, set
`SUEnableAutomaticChecks` to `false` in `App/project.yml`; then updates are only looked for when asked.

## Honest risks

- **The signature check is the whole defence.** Sparkle checks every downloaded zip's EdDSA signature against the
  public key in the app before it touches anything. A swapped file on GitHub, or someone in the middle of the
  download, fails that check. Anyone holding the private key can publish an update every copy will accept, so the
  secret and its backup matter.
- **Permissions can be asked for again after an update.** macOS remembers permissions (microphone, speech
  recognition, Accessibility for the double tap, Automation for Spotify, Notes and the browser) per code signature.
  An ad hoc signature is different for every build, so after an update macOS may treat the app as new and ask again,
  or quietly stop a permission working until it is switched off and on in System Settings. Only a paid Developer ID
  fixes this for good. This is the main cost of not paying Apple.
- **Gatekeeper on the first download.** The **Open Anyway** step (or the `xattr` command) is needed once per download from a browser.
  Sparkle clears the "downloaded from the internet" mark from the updates it installs, so those open without it.
- **No Homebrew cask.** Homebrew only accepts notarised apps.
- **Not yet confirmed end to end.** Real releases have gone out this way since 2.0.0 (tag pushed, the run on GitHub,
  each release with its `appcast.xml`). What has not yet been watched is an older downloaded copy offering and
  installing a newer one by itself. To check: install one release by hand from its dmg, then wait for (or ask for)
  the next one.

## Why the appcast is a release file, not a GitHub Pages site

The app reads `https://github.com/adisharma200606-star/consigliere/releases/latest/download/appcast.xml`.
GitHub turns `releases/latest/download/<file>` into the file attached to the newest proper release, so each release
carries its own appcast and the address never changes. Nothing else has to be switched on, no extra branch is
pushed, and the release run needs no permission beyond making releases. GitHub Pages would work too, but needs Pages
enabled, a branch to keep the file on, and a step that commits to it on every release, which is more to break for the
same result. The cost of the choice: the appcast lists only the newest version, which is all Sparkle needs.

## Keeping it in shape

- **Updating Sparkle.** Change `exactVersion` under `Sparkle:` in `App/project.yml`. Read Sparkle's changelog first.
- **The Xcode project is not in git.** Since 14 December 2026 it is made by XcodeGen on every build (`install.sh`,
  CI and the release run all do it), so an edit Xcode makes to it can never block an update. Change `App/project.yml`
  instead. The first `install.sh` run after that change may fail once at "Building", because the old script was still
  the one running when the project file was removed; run it again.
