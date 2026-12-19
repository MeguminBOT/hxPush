# Changelog

## [0.0.6] - 2026-12-19

- Update the terminal screenshots and the list of colors
- Give values and settings their own color on the command line
- Show the terminal menus, setup and a release in the docs
- Do not show the next version's problems right after a successful release
- Show the web UI in the docs with screenshots
- Say which systems hxPush is tested on
- Document terminal colors and automatic shutdown, and clarify that logins are never logged
- Add the terminal colors switch to Settings and say that logins are never logged
- Color the command line where the terminal supports it, with a setting to turn it off

## [0.0.5] - 2026-12-18

- Document the menus and the guided setup
- Choose in Settings whether hxpush opens the web UI or the menus
- Add interactive menus (hxpush cli), guided setup, and the accounts and settings commands

## [0.0.4] - 2026-12-15

- Small rewording changes

## [0.0.3] - 2026-12-15

- Rebuild run.n
- Update GUI to match the added Github release support.
- Add support to generate Github releases from tag.

## [0.0.2] - 2026-12-15

Fixed:
- The haxelib.json tab edits releasenote in a multi-line box, so its line breaks are kept

## [0.0.1] - 2026-12-15

First release.

- Releases a haxelib library in one step: bumps the version, writes the release note and changelog, commits, tags, pushes and submits to haxelib.
- Checks everything before changing anything, and finishes a release that stopped part way.
- Command line and a local web UI.
- Release notes from commit subjects, as written or sorted by a template (Conventional Commits, Gitmoji and more) or your own rules.
- Logins in the OS keychain only, confirmation with Windows Hello, Touch ID or polkit, and signed security settings.
