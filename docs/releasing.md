# Releasing

## The steps

A release runs these steps, in this order:

| Step | What it does |
|---|---|
| Commit haxelib.json and changelog | Sets `version` and `releasenote` in `haxelib.json`, adds a section to the changelog, and commits both as `Release x.y.z`. If that commit fails, both files are put back. With the changelog off, the step is **Commit haxelib.json**. |
| Tag v1.2.3 | Puts an annotated tag, named by the tag format (default `v{version}`), on that commit. The tag message holds the release notes. |
| Push to remote | Pushes the release branch and the tag to `origin`. |
| Create GitHub release | Off by default. Creates the release page for the tag, with the notes in Markdown. See [GitHub releases](#github-releases). |
| Create GitLab / Codeberg / Gitea release | Not available yet. Leave these off. |
| Submit to haxelib | Builds the package from the tag and uploads it. |

Committing, tagging and pushing are not optional, so every haxelib version has a tag and a commit you can find.
The changelog can be turned off with `updateChangelog`, and Submit to haxelib with `publishHaxelib`
(see [Configuration](configuration.md)).

## Choosing the version

The next version is the current `version` in `haxelib.json`, bumped:

| Bump | Example |
|---|---|
| patch | 1.2.3 → 1.2.4 |
| minor | 1.2.3 → 1.3.0 |
| major | 1.2.3 → 2.0.0 |

A bump always drops a prerelease suffix: `1.0.0-rc.1` patched is `1.0.1`. The new version must be higher than the
version of the last tag.

## Checks before anything changes

A release, and a dry run, first works out the plan and checks it. Any problem stops the release before a file is
written:

- `haxelib.json` exists, has a valid version and all required fields
- the folder is a git repository with no uncommitted changes
- you are on the release branch (default `main`)
- the new tag is a valid name and does not exist yet
- the new version is higher than the last tag
- there is a remote named `origin`
- there is at least one commit since the last tag, so the notes are not empty
- every release note rule is a valid regular expression
- git hooks and repository commands in the folder have been approved
- when creating a GitHub release: an account is connected and `origin` is on github.com
- when submitting to haxelib: an account is connected and its user is in `contributors`

When creating a GitHub release, a real release (not a dry run) also asks GitHub, still before any change, whether the
token may create releases in the repository. The question is an incomplete request that GitHub always refuses, so it
creates nothing.

When submitting to haxelib, a real release also asks the haxelib server:

- the login is accepted
- you are a contributor of the library, or, for a new library, its first contributor
- every dependency exists on haxelib
- this version is not on haxelib yet (the server would overwrite it)
- the package is valid: `haxelib.json` at its root, no `.git`, `.svn` or `.hg` folder, and the `classPath` and
  documentation files present

Then the before command runs, if there is one. If it fails, nothing is released.

## The package

The haxelib package is built with `git archive` from the release tag. It holds exactly what is committed at that
tag:

- Uncommitted and untracked files are never uploaded.
- Files marked `export-ignore` in `.gitattributes` are left out, the same as in GitHub's source downloads.
- When `haxelib.json` lives in a subfolder (`manifestPath`), only that subfolder is packaged.

A typical `.gitattributes` for a library:

```
/.gitattributes export-ignore
/.gitignore export-ignore
/test export-ignore
/.github export-ignore
```

If `export-ignore` removes something haxelib needs, the release stops with a message that names it.

## GitHub releases

1. Open **Accounts**, then **GitHub**, and follow **Create a token on GitHub**. Choose a fine-grained token with access
   to your library repositories and the repository permission **Contents** set to **Read and write**.
2. Paste the token and press **Connect**. On the command line, `hxpush accounts connect github` does the same. hxPush checks it with GitHub and keeps it in your OS keychain.
3. Turn on **GitHub release** in the library's Config tab, or run `hxpush config set publishGitHub on`.

The page is named after the tag and holds the release notes in Markdown. If you edited the notes, it holds them as you
wrote them. A release page that already exists for the tag is kept as it is. The page is created before the haxelib
submit. Only github.com works, not GitHub Enterprise servers.

## When a release stops part way

hxPush records each finished step. If a step fails, the error says which one, and running the release again
finishes only the steps that are left, with the same version, tag and notes. For example, if the push fails
because you are offline, the commit and tag stay, and the next `hxpush release` only pushes and submits.

This works while the release commit is still the last one, or the tag still points at it. If you commit something
else in between, the next release starts a new version and warns about the unfinished one.

## Repository commands and git hooks

A library can run a command before and after a release (`beforeCommand`, `afterCommand`), for example to run the
tests or build the docs. Commands run in the library folder through the system shell.

- A failing before command stops the release before any change.
- A failing after command is reported, but the release is already done.

git hooks in the folder (such as `pre-commit`) run when hxPush commits. Because hooks and commands from a repository
can run anything, hxPush runs neither until you approve them: with `hxpush approve`, `release --approve-commands`,
or **Approve** on the Config tab. If they change, they need approving again.

## Dry runs

`hxpush release --dry-run` and **Dry run** in the UI show the version, tag, notes and steps and run the local
checks. They change nothing and send nothing. In the UI, a library with **Dry run first** on (the default) keeps
**Release** off until a dry run passed.

## Self-hosted haxelib

Set **Server** on the haxelib account to the address of your server, such as `https://haxelib.example.com/`.
Plain `http://` is only accepted for `localhost` and `127.0.0.1`, which is handy for testing against a local
haxelib server.
