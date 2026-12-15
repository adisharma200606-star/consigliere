## What this changes

<!-- One thing per pull request. What changed, and why. Link the issue if there is one ("Fixes #12"). -->

## How I checked it

<!-- What you ran, and what you tried in the running app. If you could not run it on a Mac, say so: that is fine, it just needs to be known. -->

- [ ] `node --test reference-js/*.test.js` passes, and any fixtures it rewrote are committed
- [ ] `swift test` passes
- [ ] The app builds (`cd App && xcodegen generate`, then the **Consigliere** scheme, or `scripts/install.sh`)
- [ ] Tried in the running app on macOS ___ (or: could not try it on a Mac)

## The house rules

- [ ] Behaviour that decides **what opens** or **what is planned** changed in `reference-js/` first, then in Swift. No file in `fixtures/` was edited by hand.
- [ ] The action still comes first, and stays under 1.5 seconds from Enter.
- [ ] He still never speaks first, and nothing new watches the screen or what is typed.
- [ ] Anything new that leaves the Mac is listed in `PRIVACY.md`. No key or token is written to a file or a log.
- [ ] `docs/GUIDE.md` is updated if what the user sees changed, and `CHANGELOG.md` has a line if people will notice it.

<!-- Comments explain why, in plain words. CONTRIBUTING.md has the rest. -->
