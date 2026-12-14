# hxPush

[![haxelib](https://badgen.net/haxelib/v/hxPush?label=haxelib&color=orange)](https://lib.haxe.org/p/hxPush)
[![license](https://badgen.net/github/license/MeguminBOT/hxPush)](LICENSE)
[![Haxe](https://badgen.net/badge/Haxe/4.3/orange)](https://haxe.org/)

**A release manager for haxelib.** Bumps the version, writes the release note and changelog, commits,
tags, pushes and submits to haxelib. Command line or local web UI.

> **Early version.** Tested on Windows. GitHub, GitLab and Codeberg release pages are not done yet.

## Install

```
haxelib install hxPush
haxelib run hxPush setup    # optional: adds the hxpush command
```

Needs git and Haxe with haxelib.

## Use

```
hxpush                        # web UI
hxpush release patch          # patch, minor or major
hxpush release patch --dry-run
hxpush help
```

Nothing is changed until the checks pass: clean tree, new tag, and for haxelib your login,
contributors, dependencies and the package contents. If a release stops halfway, run it again to
finish it.

Release notes are the commit subjects since the last tag. Templates (Conventional Commits, Gitmoji and
more, or your own rules) can sort them into sections.

## Security

- Logins live in the OS keychain only, never in config files, URLs or arguments.
- Sensitive actions (logins, releases, repository commands) ask Windows Hello, Touch ID or polkit first.
- Saved logins can be encrypted with your Windows Hello key.
- Repository commands and git hooks only run after you approve them.
- Settings changed by another program are reset to safe values.
- Secrets are redacted in logs and hidden in the UI until you press Show.
- No telemetry. The UI is served on localhost to one window only.

## Build

```
native\windows\build.cmd    # bin/hxpush-hello.exe
haxe build.hxml             # ui/dist/ui.js and run.n
```

## License

[MIT](LICENSE)
