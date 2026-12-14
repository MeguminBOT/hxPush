# hxPush

Manage your own haxelib releases from the command line or a local web UI. Pure Haxe.

**Early version.** You can browse your libraries, edit `haxelib.json` and the changelog, set up release note rules and do a release dry run. Publishing a release (git hosts and haxelib submit) is not implemented yet. Windows is tested; macOS and Linux have only been tried in containers so far.

## Install

```
haxelib git hxPush https://github.com/MeguminBOT/hxPush.git
```

It needs git and Haxe with haxelib (Neko comes with it). Nothing has to be built.

## Use

Install the `hxpush` command once:

```
haxelib run hxPush setup
```

Then, from any folder:

```
hxpush                              # opens the UI in your browser
hxpush release patch --dry-run      # in a library folder
```

The UI runs on a small local server that stays on while its browser window is focused or an action is running, and stops by itself after 10 minutes without either. Run `hxpush` again to reopen it.

Without the setup step, type `haxelib run hxPush` instead of `hxpush`. To remove the command, run `hxpush setup --remove` before uninstalling the library.

On Windows the command is placed next to `haxelib`. On macOS and Linux it goes to `/usr/local/bin`, or `~/.local/bin` if that is not writable. `hxpush setup <folder>` picks the folder yourself.

`release` takes `patch`, `minor` or `major`.

`haxelib run` starts the tool with Neko. To run it with Haxe's interpreter instead, without Neko:

```
haxe -lib hxPush --run hxpush.Run               # takes the same commands
```

A library can carry an optional `.hxpush.json` that overrides your settings for it, with keys such as `branch`, `tagFormat`, `beforeCommand` and `publishGitHub`. Commands set there, and git hooks in the folder, only run after you approve them (Approve in the UI, or `--approve-commands`), and need approval again whenever they change.

Other commands: `hxpush security` shows how this computer confirms it is you, `hxpush security setup` asks the security questions in the terminal, `hxpush security reset` starts over, and `hxpush help` lists everything.

## Confirming it is you

The first time you start hxPush it asks how to protect you, and it asks again when a part of the app needs a new choice or your computer gains a way to confirm it is you.

Before hxPush shows, saves or deletes a login, allows repository commands, or changes its security settings, your system asks you to confirm:

- Windows: Windows Hello (PIN, fingerprint or face).
- macOS: Touch ID or your password. This goes through `swift`, which comes with the Xcode Command Line Tools; without them hxPush cannot ask.
- Linux: your fingerprint (fprintd) where one is enrolled, otherwise your password through polkit in a desktop session.

You can turn confirmation off in Settings, which asks one last time.

On Windows you can also encrypt saved logins with your Windows Hello key. This cannot be undone: to turn it off, set hxPush up again with Start over in Settings (`hxpush security reset`), which deletes the saved logins. On macOS, saved logins are also sealed with the Secure Enclave where available.

Where your system can confirm it is you, hxPush signs its security settings and puts them back to safe values when another program changes them. When started through haxelib it also checks that its own UI and helper files are the ones it was built with. Only approve a confirmation prompt right after you clicked something in hxPush. No tool can protect you from software that already controls your account, so keep your computer clean.

## Privacy

No telemetry. hxPush only goes online when you run an action that needs it. Passwords and tokens are kept in your operating system's keychain (on Linux: GNOME Keyring, KWallet or KeePassXC, through `secret-tool`, Python or `kwallet-query`, whichever is there), redacted in logs and hidden in the UI until you press Show.

## Build from source

`run.n`, `ui/dist/ui.js` and `bin/hxpush-hello.exe` are committed, so rebuild them after changing the code:

```
native\windows\build.cmd   # bin/hxpush-hello.exe, the Windows Hello helper (first)
haxe build.hxml            # ui/dist/ui.js and run.n
```

## License

MIT
