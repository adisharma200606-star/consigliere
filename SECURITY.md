# Security

## Reporting a vulnerability

Please do not open a public issue for a security problem.

Report it privately through GitHub instead: on this repository, open the **Security** tab and choose **Report a vulnerability**. Only the maintainer can see the report.

Include what you found, how to reproduce it, and which version or commit you tried. A small proof is more useful than a long description.

This is a one-person project, so there is no bounty and no promised response time. You will get an answer, and credit in the fix if you want it.

## Which versions get fixes

Only the newest release and `main`. A fix goes out as a new release, and downloaded copies are offered it by the built-in updater; older versions are not patched separately. A copy built from source gets the fix by running `scripts/install.sh` again.

## What is worth reporting

Anything that could expose something the app is trusted with, for example:

- an API key or the Spotify refresh token leaving the Keychain, or ending up in a file or a log;
- data going to a service that `PRIVACY.md` does not list, or more data than it says;
- the local Spotify login callback (`http://127.0.0.1:8973/callback`, which listens on this Mac only, and only during a login, for at most three minutes) accepting something it should not;
- a crafted config, stash, lyrics file or drag-and-drop that makes the app run something it should not.

## Known and by design

- The app is not sandboxed and is not distributed through the Mac App Store. It needs Accessibility (for the tap shortcuts), Automation (to read the front browser tab and control Notes, Spotify and Music), the microphone and speech recognition, and Reminders.
- Screen rotation uses a private macOS framework, MonitorPanel.
- Everything under `~/.consigliere/` is plain, unencrypted text, readable by anything running as your user. Secrets are not stored there.
