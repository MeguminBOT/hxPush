# hxPush

[![haxelib](https://badgen.net/haxelib/v/hxPush?label=haxelib&color=orange)](https://lib.haxe.org/p/hxPush)
[![license](https://badgen.net/github/license/MeguminBOT/hxPush)](LICENSE)
[![Haxe](https://badgen.net/badge/Haxe/4.3/orange)](https://haxe.org/)

**A release manager for haxelib.** Automatically bump version, create release tag, release notes and changelog for both your repository and haxelib simultaneously. 
Use it from interactive menus in your terminal, single commands, or a local web UI.
This haxelib and its repo were made using the tool.

![The Release tab after a dry run: version bump, release notes, haxelib.json after the release and the steps](https://raw.githubusercontent.com/MeguminBOT/hxPush/main/docs/images/release-dry-run.png)

> **Early version.** Tested on Windows with GitHub, and on Linux (Debian) in Docker. Not tested on macOS yet, so
> reports are welcome. GitLab and Codeberg release pages are not done yet.

## Install

```
haxelib install hxPush
haxelib run hxPush setup    # guided: the hxpush command, security, accounts, release notes
```

Requirements:
- git
- haxe
- neko (optional)

## Use

```
hxpush                        # web UI, or the menus if you choose them in setup
hxpush cli                    # menus in the terminal, with everything the web UI has
hxpush ui                     # web UI
hxpush release                # asks patch, minor or major, shows the notes, releases
hxpush release minor --dry-run
hxpush help                   # manifest, changelog, config, accounts and more
```

See every page of the web UI in [Web UI](docs/web-ui.md).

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
- Security settings changed by another program are reset to safe values.
- Passwords and tokens are never written to logs or output. hxPush only says whether a login is valid.
- A saved login is only displayed when you press Show. With confirmation on, hxPush first checks it is you.
- Zero telemetry, and error logging is off by default.
- The UI is served on localhost to one window only, and its server closes by itself after 10 minutes without activity.

Better security on Linux and macOS is in the works.

## Docs

[Getting started](docs/getting-started.md) · [Releasing](docs/releasing.md) ·
[Release notes](docs/release-notes.md) · [Command line](docs/command-line.md) · [Web UI](docs/web-ui.md) ·
[Configuration](docs/configuration.md) · [Security](docs/security.md)

## Build

```
native\windows\build.cmd    # bin/hxpush-hello.exe
haxe build.hxml             # ui/dist/ui.js and run.n
```

## License

[MIT](LICENSE)
