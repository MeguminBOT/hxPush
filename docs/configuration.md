# Configuration

Settings come from three places, each overriding the one before:

1. The defaults below.
2. Your settings, kept in hxPush's settings folder and changed with `hxpush config set` or the Config tab.
3. `.hxpush.json` in the library's repository, if there is one.

## Library settings

| Key | Default | Meaning |
|---|---|---|
| `branch` | `main` | Releases are made from this branch. |
| `tagFormat` | `v{version}` | The tag name. Must contain `{version}`. Also used to find the last release tag. |
| `manifestPath` | `haxelib.json` | Where `haxelib.json` lives, relative to the folder. A subfolder is also what gets packaged. |
| `changelogPath` | `CHANGELOG.md` | The changelog, relative to the folder. `.md`, `.markdown`, `.txt` or no extension. |
| `beforeCommand` | empty | Runs before a release. A failure stops it. |
| `afterCommand` | empty | Runs after a successful release. |
| `publishHaxelib` | on | Submit to haxelib. |
| `publishGitHub` | off | Create a release page on GitHub. See [Releasing](releasing.md#github-releases). |
| `publishGitLab`, `publishGitea` | off | Release pages. Not available yet: leave off. |
| `updateChangelog` | on | Add a section to the changelog on each release. |
| `dryRunFirst` | on | In the UI, require a passing dry run before **Release**. |
| `overrideRules` | off | Use this library's own release note `rules` instead of the Templates page. `ownRules` on the command line. |
| `rules` | empty | This library's own rules. See [Release notes](release-notes.md#rules). |

Paths must stay inside the library folder and cannot point into `.git`.

```
hxpush config
hxpush config set branch master
hxpush config set tagFormat {version}
hxpush config set publishHaxelib off
```

## .hxpush.json

A file in the repository that holds settings for everyone who releases the library. It takes any of the keys
above:

```json
{
  "branch": "master",
  "tagFormat": "{version}",
  "changelogPath": "docs/CHANGELOG.md",
  "beforeCommand": "haxe tests.hxml"
}
```

Values that are not of the right type are ignored. Commands set here only run after you approve them, the same as
git hooks: a repository you cloned should not be able to run something on your computer just because you released
it. If the commands change, they need approving again. Changing your own commands with `config set` asks you to
confirm it is you, when you have that on.

## App settings

Set on the Settings and Templates pages.

| Setting | Default | Meaning |
|---|---|---|
| Use a template | off | Sort release notes with a template. Off lists commit subjects as written. |
| Template | `conventional` | The template in use. `custom` uses your own rules. |
| Strip PR numbers | off | Remove a trailing `(#123)` from each line, with templates on. |
| Capitalize first letter | on | With templates on. |
| Confirm it is me | asked on first run | Ask Windows Hello, Touch ID or polkit before sensitive actions. |
| Encrypt logins with Windows Hello | asked when you first open Accounts | Windows only. Once on, stays on. |
| Save error logs locally | off | Not implemented yet. hxPush writes no logs. |
| Check for tool updates | off | Not implemented yet. |
| Offline mode | on | No effect yet: hxPush already only goes online for an action that needs it. |
| Theme | system | system, light or dark. |

## Settings folder

| System | Folder |
|---|---|
| Windows | `%APPDATA%\hxpush` |
| macOS | `~/Library/Application Support/hxpush` |
| Linux | `$XDG_CONFIG_HOME/hxpush` or `~/.config/hxpush` |

The `HXPUSH_CONFIG_DIR` environment variable points hxPush at another folder, which is useful for testing. The
folder holds `config.json` with your settings and library list. Logins are never stored there: they are in your OS
keychain.

The security settings in `config.json` are signed, with Windows Hello where it is set up and otherwise with a key in
Credential Manager, your keychain or your keyring: if another program changes them, hxPush puts them back to safe values. See
[Security](security.md#protected-settings).
