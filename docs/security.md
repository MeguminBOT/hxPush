# Security

hxPush handles a login that can publish code to haxelib, and it runs git in folders you may have cloned from
someone else. This page covers how it protects both.

## Logins

Logins are kept in your OS keychain, and only there:

| System | Keychain |
|---|---|
| Windows | Credential Manager |
| macOS | Keychain |
| Linux | Secret Service (GNOME Keyring, KWallet 6, KeePassXC and others), or KWallet on older KDE |

They never go in config files, URLs, command line arguments or environment variables. Values are passed to the
keychain tools on stdin, so they do not show in process lists.

For haxelib, hxPush keeps the hash that haxelib expects instead of your password. That hash works like a password
for haxelib, so it gets the same care.

### What hxPush says about a login

Passwords and tokens are never part of hxPush's output or logs. When it checks a login, it only reports the result:
that the login works, or that it was rejected.

The one way to see a saved login is to ask for it with **Show** under **Accounts**. With confirmation
on, hxPush first checks it is you. The login appears on your screen only and is not logged.

Git and the commands you set for a release write their own output, which hxPush passes on. As a safeguard, if that
output contains a login hxPush is using, or something that looks like a GitHub or GitLab token, `***` is shown instead.

## Confirming it is you

With confirmation on (asked on first run), hxPush asks your system to confirm it is you before:

- showing, saving or deleting a login
- releasing
- approving git hooks or repository commands
- changing the commands a library runs
- changing security settings

| System | How |
|---|---|
| Windows | Windows Hello (face, fingerprint or PIN) |
| macOS | Touch ID or your password. Needs the Xcode Command Line Tools (`xcode-select --install`). |
| Linux | Your fingerprint (fprintd) where one is enrolled, otherwise your password through polkit in a desktop session |

Only approve such a prompt right after you did something in hxPush.

## Encrypted logins (Windows)

On Windows, saved logins can also be encrypted with your Windows Hello key, so other programs that can read
Credential Manager still cannot use them. Using or showing a login then asks Windows Hello. A release that uses both your GitHub
and haxelib logins asks once for each.

Once on, encryption stays on. Turning it off takes **Start over** (Settings, or `hxpush security reset`), which
deletes your saved logins and asks the security questions again.

## Repository commands and git hooks

A folder can carry git hooks, and `.hxpush.json` can set commands to run before and after a release. Both run
programs on your computer, so hxPush runs neither until you approve them, and asks again when they change. Until
then it does not commit or release in that folder. See [Releasing](releasing.md#repository-commands-and-git-hooks).

A repository's own `core.editor` is also ignored when hxPush opens your editor.

## Protected settings

The settings that decide what runs without asking (confirmation, encryption, approvals and library commands) are
signed. If another program changes them in `config.json`, hxPush puts them back to safe values: confirmation and
encryption on, approvals and commands cleared. It tells you when that happened.

| System | Signed with | Changing a protected setting |
|---|---|---|
| Windows | Windows Hello | asks Windows Hello |
| Windows without Windows Hello | a key hxPush keeps in Credential Manager | asks nothing: there is no way to confirm |
| macOS, Linux | a key hxPush keeps in your keychain or keyring | asks Touch ID, your fingerprint or polkit where one is available |

Where a stored key signs, it is created the first time you change a protected setting. Signing does not need a way
to confirm it is you, so it also works on a computer without a desktop session. Without a keychain or keyring,
protected settings cannot be changed.

If the key cannot be reached, for example while your keyring is locked, hxPush uses the safe values for now and
leaves the file as it is. Unlock the keyring and try again. Saving a setting before then clears the approvals and
commands.

If you set up Windows Hello later, it takes over signing. Settings signed with the stored key are then put back to
safe values once, and hxPush says so: approve and set them again.

## The web UI

- It listens on `127.0.0.1` only.
- The launch link works once, for two minutes, and gives that one window a session token. Other pages and
  programs cannot use it.
- The server closes by itself after 10 minutes without activity, so it is not left running. See [Web UI](web-ui.md#automatic-shutdown).
- The page does not receive a saved login until you press **Show**, and with confirmation on it checks it is you first.

## Files

hxPush only writes `haxelib.json` and the changelog, and refuses paths that lead outside the library folder or into
`.git`, including through links. A failed release commit puts both files back.

## Privacy

- Zero telemetry. Nothing about you or your libraries is sent anywhere.
- hxPush writes no log files. The setting for a local error log is off by default and does nothing yet.
- hxPush only goes online for an action you run: talking to haxelib or GitHub, pushing with git, or testing a connection.
- Passwords and tokens are never in its output or logs, only whether a login is valid. See [Logins](#what-hxpush-says-about-a-login).

## Limits

These protections are aimed at everyday risks: a script reading your settings, a cloned repository with a hostile
hook, a page in your browser poking at the local server. A program already running as you with full access can
still do what you can.

Where a stored key signs (macOS, Linux, Windows without Windows Hello), a program that can read your unlocked
keychain can also read the key and sign its own changes. The Windows Hello key cannot be read that way.

Confirmation and encryption are strongest on Windows today. Better security on Linux and macOS is in the works.
