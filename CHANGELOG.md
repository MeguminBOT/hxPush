# Changelog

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
