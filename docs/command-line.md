# Command line

```
hxpush [command] [arguments]
haxelib run hxPush [command] [arguments]
```

With no command, the [web UI](web-ui.md) starts, or the [menus](#cli) if you chose them in setup. Library commands work on the folder you run them in. The
command line goes through the same code as the UI, so its checks and confirmations are the same.

The screenshots on this page show demo libraries and a demo account.

## cli

```
hxpush cli
```

Opens menus in the terminal with everything the web UI has: your libraries with their Release, haxelib.json,
Changelog and Config screens, and Templates, Accounts and Settings.

| Key | Does |
|---|---|
| Up, Down | Move |
| Enter, Right | Select |
| Left, `q`, Backspace | Go back |
| `1` to `9` | Select directly, in menus with up to nine entries |
| `0` | Go back |
| Ctrl+C | Quit. Anything already saved is kept |

Esc goes back too; on macOS and Linux press it twice. Longer texts, such as release notes, open in
[your editor](#the-editor). Where single keys cannot be read, as with piped input or `TERM=dumb`, the menus show
numbers to type instead.

![The main menu](images/cli-menu.png)

A library, its `haxelib.json` and its settings:

![The menu of a library, with a warning about programs that are not approved](images/cli-library.png)

![The haxelib.json fields](images/cli-haxelib-json.png)

![The release settings of a library](images/cli-config.png)

Templates, accounts and app settings:

![Release note templates](images/cli-templates.png)

![Accounts, with haxelib connected](images/cli-accounts.png)

![App settings](images/cli-settings.png)

## release

```
hxpush release [patch|minor|major] [--dry-run] [--yes] [--notes <file>] [--approve-commands]
```

Checks the library, shows the plan, and releases it after you agree.

1. Shows the library, its version, and any git hooks or repository commands.
2. Without a bump, asks for one: `[p]atch 1.2.4, [m]inor 1.3.0, ma[j]or 2.0.0`. Enter picks patch, and so do
   `--dry-run` and `--yes`.
3. Shows the new version and tag, the release notes, the steps, warnings and problems. Any problem stops here.
4. Asks `Release 1.3.0? [y]es, [e]dit the notes, [n]o`. **e** opens the notes in your editor and asks again.
5. Prints each step as it runs: `[1/4] Commit haxelib.json and changelog`.

![A release from the plan to the last step](images/cli-release.png)

A problem stops it before anything changes:

![A dry run that fails because there are no new commits](images/cli-release-problem.png)

| Option | Effect |
|---|---|
| `patch`, `minor`, `major` | The bump. Skips the question. |
| `--dry-run` | Only check and show the plan. Changes nothing. |
| `--yes`, `-y` | Do not ask before releasing. Without it, a closed input (as in a script) changes nothing. |
| `--notes <file>` | Use the release notes in this file. |
| `--approve-commands` | Approve the folder's git hooks and repository commands shown in step 1. |

Your system may still ask you to confirm it is you (Windows Hello, Touch ID, polkit) when you have that on.

When the last release stopped part way, `release` offers to finish it instead: see
[Releasing](releasing.md#when-a-release-stops-part-way).

### The editor

**e** uses the editor git uses for commit messages, from your own settings, in this order: `GIT_EDITOR`, your
global `core.editor`, `VISUAL`, `EDITOR`. A repository's own `core.editor` is ignored, since a repository could set
it to anything. With none set, Notepad opens on Windows and `vi` elsewhere.

## list

```
hxpush list [--refresh]
```

Your libraries: the folders you added and the current folder when it has a `haxelib.json`. With a haxelib
account connected, also the libraries on your account that have no folder here yet. `--refresh` asks haxelib for
that list again and adds the folders it finds on this computer.

![Your libraries, and one on haxelib without a folder](images/cli-list.png)

## add

```
hxpush add [folder]
```

Adds a library folder, the current one by default.

## manifest

```
hxpush manifest
hxpush manifest set <field> <value>
hxpush manifest unset <field>
```

Shows `haxelib.json` and any missing required fields. `set` and `unset` change one field, save the file and commit
it as `Update haxelib.json`. Formatting and fields hxPush does not know are kept.

| Field | Value |
|---|---|
| `name`, `version`, `url`, `license`, `releasenote`, `description`, `classPath`, `main` | Text |
| `contributors`, `tags` | Comma separated: `tools, release` |
| `dependencies` | Comma separated `name:version`, version optional: `hxcpp:4.3.2, format` |
| `documentation` | `defines=path, metadata=path` |

Required fields cannot be unset.

## changelog

```
hxpush changelog
hxpush changelog add [patch|minor|major]
```

Shows the changelog. `add` inserts a section for the next version with the generated notes, and commits it.

## config

```
hxpush config
hxpush config set <key> <value>
```

Shows or changes this library's release settings. Switches take `on` or `off`. The keys are listed in
[Configuration](configuration.md#library-settings). Values from `.hxpush.json` in the repository win over yours,
and `config` says when there is one.

## accounts

```
hxpush accounts
hxpush accounts connect <haxelib|github|gitlab|gitea>
hxpush accounts test <haxelib|github|gitlab|gitea|git>
hxpush accounts disconnect <haxelib|github|gitlab|gitea>
```

Shows which logins are saved, and your git name, email and credential helper. `connect` asks for the login, and
replaces a saved one only once the new one is accepted. Passwords and tokens are typed at a hidden prompt, never
given as an argument, so `connect` needs a real terminal. `test git` tries the remote of each library.

On Windows the hidden prompt takes letters, digits and common symbols. For a password with other characters, such as
`ø`, use the web UI. Paste with a right click.

## settings

```
hxpush settings
hxpush settings set <key> <value>
```

Shows or changes the [app settings](configuration.md#app-settings).

### Colors

The command line uses colors where the terminal supports them: magenta for the value of a setting or field, green
for done and on, gray for off, yellow for warnings, red for problems. They follow your terminal's own color theme. `hxpush settings set colors off` turns them off, as does
**Settings** in `hxpush cli` or the web UI.

Output sent to a file or another program never has colors. They also stay off when the `NO_COLOR` environment
variable is set, when `TERM` is `dumb`, and in Windows consoles older than Windows 10 or in legacy console mode.

## templates

```
hxpush templates
hxpush templates on | off
hxpush templates use <conventional|gitmoji|brackets|verbs|all|plain|custom>
```

Shows the release note templates, turns them on or off, or chooses one. `use` turns them on. Custom rules are
edited under **Templates** in `hxpush cli` or the web UI. See [Release notes](release-notes.md).

## approve

```
hxpush approve
```

Lists the folder's git hooks and repository commands and asks you to type `yes` to approve them. Read them first.

## ui

```
hxpush ui [--no-browser]
```

Starts the web UI and opens it in your browser. With `--no-browser` it only prints the link.
The server closes by itself after 10 minutes without activity, or when you press Ctrl+C. See
[Web UI](web-ui.md#automatic-shutdown).

## setup

```
hxpush setup [folder] [--no-questions]
hxpush setup --remove
```

Installs the `hxpush` launcher and asks about security, accounts and release notes. With `--no-questions`, or
without a terminal, it only installs the launcher. `--remove` removes the launcher. See [Getting started](getting-started.md#install).

## security

```
hxpush security
hxpush security setup
hxpush security reset
```

Shows how this computer confirms that it is you, and which protections are on. `setup` asks the security questions
again. `reset` deletes your saved logins and starts the security setup over. See [Security](security.md).

## version, help

```
hxpush version
hxpush help
```

## Exit codes

`0` on success, `1` when something failed, a check found a problem, or you answered no.
