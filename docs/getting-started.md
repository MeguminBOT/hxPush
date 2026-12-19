# Getting started

## Requirements

- Haxe 4.3 with haxelib
- git on your `PATH`, set up so `git push` works from a terminal (hxPush uses your own git, SSH keys and
  credential helpers)
- A library folder that is a git repository with a `haxelib.json` and a remote named `origin`

hxPush is tested on Windows with GitHub, and on Linux (Debian) in Docker. Fingerprint and polkit prompts on Linux, and
macOS as a whole, are supported in the code but not tested yet.

## Install

```
haxelib install hxPush
haxelib run hxPush setup
```

`setup` walks you through six steps. Every one can be skipped, and running it again keeps what you set before.

1. **The hxpush command**: a small launcher that calls `haxelib run hxPush`, so updating the library needs no new
   setup.
2. **Security**: whether to confirm it is you before sensitive actions and, on Windows, whether to encrypt saved
   logins. See [Security](security.md).
3. **Haxelib**: your username and password. They are checked with the server before anything is saved.
4. **GitHub**: a token, only needed for release pages.
5. **Release notes**: whether to sort them into sections, and with which template.
6. **Web UI or command line**: which one plain `hxpush` opens.

![The start of setup, asking the first security question](images/cli-setup.png)

It ends with a summary:

![The last steps of setup and the summary](images/cli-setup-done.png)

In a script, or with `--no-questions`, setup only installs the launcher. Where it goes:

| System | Folder |
|---|---|
| Windows | `%HAXEPATH%`, or the folder that holds `haxelib.exe` |
| macOS, Linux | `/usr/local/bin` or `~/.local/bin` |

Pass a folder to choose another one: `haxelib run hxPush setup <folder>`. `setup --remove` removes the launcher
again. Setup never overwrites or removes a file it did not create.

Without the launcher, every `hxpush ...` in these docs works as `haxelib run hxPush ...`.

## First run

If you skipped setup, the first time you open the UI or the menus, or run `hxpush release`, hxPush asks whether to **use Windows Hello, Touch ID or
your system password to confirm it is you** before sensitive actions. If this computer has no way to confirm, it
says so instead.

![The first question in the web UI: Use Windows Hello to confirm it is you?](images/first-run.png)

On Windows, the first time you open **Accounts** it also asks whether to **encrypt saved logins** with your Windows
Hello key. Once on, that stays on. See [Security](security.md).

`hxpush security setup` asks both again. `hxpush security` shows what is in effect.

## Connect haxelib

Setup offers this. To do it later, or to change the login:

- On the command line: `hxpush accounts connect haxelib`, or **Accounts** in `hxpush cli`.
- In the web UI: run `hxpush ui`, open **Accounts**, then **Haxelib**. See [Accounts](web-ui.md#accounts).

hxPush checks the login with the server and keeps it in your OS keychain. For a self-hosted haxelib server,
give its address when asked, or fill in **Server**.

**Load from haxelib** on the Releases page, or **Libraries on haxelib** in the menus, lists the libraries on your account and looks for their folders on
this computer: the folder `haxelib dev` points to, folders next to libraries you already added, and
`~/Documents/GitHub`.

## First release

From the library folder:

```
hxpush release --dry-run      # check it, change nothing
hxpush release                # pick the bump, review the notes, release
```

Or select the library in `hxpush cli` and choose **Release**, or use the **Release** tab in the web UI:

![The Release tab after a passing dry run](images/release-dry-run.png)

A release bumps the version in `haxelib.json`, writes the release note and a changelog section, commits, tags,
pushes, and submits to haxelib. [Releasing](releasing.md) covers each step.

To try it without publishing to haxelib, turn off **Submit to haxelib** first:

```
hxpush config set publishHaxelib off
```
