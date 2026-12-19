# Web UI

```
hxpush ui
```

starts a small server on `127.0.0.1` and opens a browser window. The link works once, for two minutes, so only
that window gets in. Plain `hxpush` does the same, unless you chose the [menus](command-line.md#cli) in setup.

Nothing in the UI loads from the internet.

### Automatic shutdown

The server closes by itself after 10 minutes without activity. Activity means that the hxPush window is focused or
that an action, such as a release, is running, so it never closes in the middle of a release. Press Ctrl+C in the
terminal to stop it sooner.

Once it has closed, the page can no longer do anything. Run `hxpush ui` again to get a new window.

## Releases

The list on the left holds your libraries. **+ Add library** adds a folder by its path. **Load from haxelib**
fetches the libraries on your haxelib account and looks for their folders on this computer. Libraries on your
account without a folder are listed too.

Each library has four tabs.

### Release

- **Version bump**: patch, minor or major.
- **Release notes**: generated from the commits since the last tag, editable before you release.
- **haxelib.json after release**: the file as it will be, updated as you edit the notes.
- **Steps**: what the release will do, in order. Problems, warnings and the commands that would run show here.
- **Dry run** checks everything and changes nothing. With **Dry run first** on, **Release** waits for a passing
  dry run.
- **Release 1.3.0** asks for confirmation, warning that a version on haxelib cannot be changed or removed
  afterwards, and shows the log when it is done. A release that stopped part way shows **Finish 1.3.0** instead.

### haxelib.json

A form for every field haxelib knows, with the required ones marked and checked as you type. **Save and commit**
writes `haxelib.json`, keeping its formatting, and commits it. Use this tab to create a `haxelib.json` for a new
library.

### Changelog

The changelog as Markdown, with buttons for headings, bullets, links and code. **Add section for vX.Y.Z** inserts
a section for the next version with the generated notes, for you to edit before **Save and commit**.

### Config

The library's [release settings](configuration.md#library-settings): branch, tag format, paths, commands,
where to publish, the changelog and dry run switches, and which release note rules to use. When the folder has
git hooks or repository commands you have not approved, they are listed here with **Approve**.

## Templates

Turns release note templates on or off, chooses one, and edits your custom template. A preview shows the result
on sample commits as plain text (haxelib) or Markdown (changelog, release pages). See
[Release notes](release-notes.md).

## Accounts

| Account | Used for |
|---|---|
| Haxelib | Submitting releases. Username and password; only the hash haxelib expects is kept. **Server** sets a self-hosted haxelib. |
| GitHub | Release pages. A fine-grained token with **Contents** set to **Read and write**. See [Releasing](releasing.md#github-releases). |
| GitLab | Release pages (not available yet). gitlab.com or a self-hosted instance. |
| Codeberg / Gitea / Forgejo | Release pages (not available yet). Server address and token. |
| Local git | Shows your git name, email and credential helper, and can test that each library's remote is reachable. |

Commits and pushes always use your own git setup. A saved password or token is not sent to the page until
you press **Show**, which asks you to confirm it is you when confirmation is on. It is never written to a log.

## Settings

- **Security**: confirmation with Windows Hello, Touch ID or polkit; encryption of saved logins; a test of the
  confirmation; **Start over**.
- **Stored logins**: remove a login from the keychain.
- **Privacy**: error logs (off), update checks (off), offline mode.
- **Appearance**: system, light or dark.
- **What hxpush opens**: the web UI or the menus, when you give no command.
- **Colors in the terminal**: whether the command line uses colors.
- **Settings folder**: where hxPush keeps its settings.
