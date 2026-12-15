# Command line

```
hxpush [command] [arguments]
haxelib run hxPush [command] [arguments]
```

With no command, the [web UI](web-ui.md) starts. Library commands work on the folder you run them in. The
command line goes through the same code as the UI, so its checks and confirmations are the same.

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

## templates

```
hxpush templates
hxpush templates on | off
hxpush templates use <conventional|gitmoji|brackets|verbs|all|plain|custom>
```

Shows the release note templates, turns them on or off, or chooses one. `use` turns them on. Custom rules are
edited in the UI. See [Release notes](release-notes.md).

## approve

```
hxpush approve
```

Lists the folder's git hooks and repository commands and asks you to type `yes` to approve them. Read them first.

## ui

```
hxpush
hxpush ui [--no-browser]
```

Starts the web UI and opens it in your browser. With `--no-browser` it only prints the link.

## setup

```
hxpush setup [folder]
hxpush setup --remove
```

Installs or removes the `hxpush` launcher. See [Getting started](getting-started.md#install).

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
