# Release notes

The release notes are built from the subjects of the commits since the last tag, newest first. Merge commits are
left out. The notes go into `releasenote` in `haxelib.json`, the changelog section and the tag message.

You can always edit them before releasing: **[e]dit the notes** on the command line opens them in your git editor,
and the UI has a text box. `--notes <file>` uses a file instead.

## Templates off (default)

Each commit subject becomes one line, as written:

```
- Fix crash when the list is empty
- feat: export to CSV
- Update README
```

Nothing is changed, sorted or left out.

## Templates on

A template is an ordered list of rules that sorts subjects into sections and tidies them:

```
Added:
- Export to CSV

Fixed:
- Crash when the list is empty
```

haxelib gets the plain text form above. The changelog gets Markdown, with `### Added` headings.

Turn templates on and choose one on the **Templates** page:

![The Templates page with a preview on sample commits](images/templates.png)

Or on the command line:

```
hxpush templates on
hxpush templates use gitmoji
hxpush templates off
```

| Template | Matches |
|---|---|
| `conventional`<br>Conventional commits | Conventional Commits: `feat:`, `fix(scope):`, `refactor:`, `perf:`, `feat!:` for breaking changes, `Revert "..."`. Drops `chore`, `docs`, `ci`, `test`, `build`, `style`. |
| `gitmoji`<br>Gitmoji | gitmoji.dev: `✨ Add x`, `:bug: Fix y`. Drops docs, tests, CI, config and similar. |
| `brackets`<br>Tags in brackets | A tag in brackets: `[Fix] x`, `(added) y`, `[NEW]: z`. |
| `verbs`<br>Leading verb | The first word of a plain subject: `Add ...`, `Fixed ...`, `Removing ...`. Keeps the whole subject. Drops `wip`, `bump version`, `release v1` and merges. |
| `all`<br>All of these | All of the above, in that order. |
| `plain`<br>Plain list | One `Changes` section with every subject, without the chores. |
| `custom`<br>Custom | Your own rules. |

Sections follow the [Keep a Changelog](https://keepachangelog.com) names: Breaking changes, Added, Changed,
Deprecated, Removed, Fixed, Performance, Security, Reverted. Subjects that no rule matches go to **Other**, last.

### Clean-up

With templates on, two options apply to every line:

- **Strip PR numbers** removes a trailing `(#123)`.
- **Capitalize first letter** (on by default).

## Rules

A rule has four parts:

| Field | Meaning |
|---|---|
| `pattern` | A regular expression matched against the whole subject. PCRE syntax; start with `(?i)` to ignore case. |
| `replace` | The text kept, with `$1`, `$2` for captured groups. |
| `group` | The section. `drop` leaves the commit out. Empty means Other. |
| `active` | Off rules are skipped. |

The first active rule that matches decides. Sections appear in the order of the rules that created them.

Example, to group `[ui]` commits:

```json
{"pattern": "(?i)^\\[ui\\]\\s*(.+)$", "replace": "$1", "group": "Interface", "active": true}
```

Built-in templates cannot be changed. On the Templates page or in `hxpush cli`, **Edit as custom template** copies one into your
custom template, which you can then edit. The preview next to the rules shows their result on sample commits, in
plain text or Markdown.

## Rules for one library

A library can use its own rules instead of the Templates page. On its Config tab, choose **Own rules for this
library** (**Own release note rules** in `hxpush cli`); **Copy the chosen template** starts from the current template. Own rules apply even when templates are
off.

They can also live in the repository, in `.hxpush.json`:

```json
{
  "overrideRules": true,
  "rules": [
    {"pattern": "(?i)^feat: (.+)$", "replace": "$1", "group": "Added", "active": true},
    {"pattern": "(?i)^fix: (.+)$", "replace": "$1", "group": "Fixed", "active": true}
  ]
}
```

## The changelog

When `updateChangelog` is on (the default), each release adds a section to `CHANGELOG.md` (or `changelogPath`):

```markdown
# Changelog

## [Unreleased]

## [1.3.0] - 2026-12-15

### Added
- Export to CSV
```

The section goes under `## [Unreleased]` and above the newest release. A missing changelog is created. Line endings
of an existing file are kept.

`hxpush changelog add [bump]`, or the Changelog tab, adds the next section without releasing, for when you want to
write the changelog by hand first.
