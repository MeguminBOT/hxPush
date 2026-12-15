# Getting started

## Requirements

- Haxe 4.3 with haxelib
- git on your `PATH`, set up so `git push` works from a terminal (hxPush uses your own git, SSH keys and
  credential helpers)
- A library folder that is a git repository with a `haxelib.json` and a remote named `origin`

hxPush is tested on Windows. macOS and Linux are supported in the code but have seen less testing.

## Install

```
haxelib install hxPush
haxelib run hxPush setup
```

`setup` is optional. It adds a small `hxpush` launcher that calls `haxelib run hxPush`, so updating the library
needs no new setup. Where it goes:

| System | Folder |
|---|---|
| Windows | `%HAXEPATH%`, or the folder that holds `haxelib.exe` |
| macOS, Linux | `/usr/local/bin` or `~/.local/bin` |

Pass a folder to choose another one: `haxelib run hxPush setup <folder>`. `setup --remove` removes the launcher
again. Setup never overwrites or removes a file it did not create.

Without the launcher, every `hxpush ...` in these docs works as `haxelib run hxPush ...`.

## First run

The first time you open the UI or run `hxpush release`, hxPush asks whether to **use Windows Hello, Touch ID or
your system password to confirm it is you** before sensitive actions. If this computer has no way to confirm, it
says so instead.

On Windows, the first time you open **Accounts** it also asks whether to **encrypt saved logins** with your Windows
Hello key. Once on, that stays on. See [Security](security.md).

`hxpush security setup` asks both again. `hxpush security` shows what is in effect.

## Connect haxelib

Connecting accounts is done in the web UI:

1. Run `hxpush`. A browser window opens.
2. Open **Accounts**, then **Haxelib**, and enter your haxelib username and password.

hxPush checks the login with the server and keeps it in your OS keychain. For a self-hosted haxelib server,
fill in **Server**.

**Load from haxelib** on the Releases page lists the libraries on your account and looks for their folders on
this computer: the folder `haxelib dev` points to, folders next to libraries you already added, and
`~/Documents/GitHub`.

## First release

From the library folder:

```
hxpush release --dry-run      # check it, change nothing
hxpush release                # pick the bump, review the notes, release
```

Or open the web UI with `hxpush`, select the library and use the **Release** tab.

A release bumps the version in `haxelib.json`, writes the release note and a changelog section, commits, tags,
pushes, and submits to haxelib. [Releasing](releasing.md) covers each step.

To try it without publishing to haxelib, turn off **Submit to haxelib** first:

```
hxpush config set publishHaxelib off
```
