package hxpush.core;

import hxpush.core.Config.GlobalConfig;
import hxpush.core.Config.LibraryConfig;

typedef Rule = {
	var pattern:String;
	var replace:String; // may use $1, $2 for captured groups
	var group:String; // "drop" removes the commit
	var active:Bool;
}

typedef NoteOptions = {
	var stripPrNumbers:Bool;
	var capitalizeFirst:Bool;
}

enum NoteFormat {
	PlainText; // haxelib release note field
	Markdown; // GitHub / GitLab / Gitea release pages, CHANGELOG.md
}

/**
	Turns commit subjects into grouped release notes using ordered regex rules.
	First matching active rule wins. Unmatched commits go to "Other".
	Groups appear in the order of the rules, with "Other" last.

	Rules run here (EReg, PCRE on Neko) and nowhere else. The UI must call the server for previews
	instead of re-implementing this in JavaScript, because the regex dialects differ.
**/
class ReleaseNotes {
	public static final DROP = "drop";

	static inline final SCOPE = "(?:\\(.+?\\))?";

	static function rule(pattern:String, group:String, replace = "$1"):Rule
		return {pattern: pattern, replace: replace, group: group, active: true};

	/** `type(scope): text` and `type!: text`. **/
	static function typed(types:String, group:String):Rule
		return rule("(?i)^(?:" + types + ")" + SCOPE + ": (.+)$", group);

	public static final CHORES:Rule = rule("(?i)^(?:chore|docs|ci|test|tests|build|style)" + SCOPE + ":.*$", DROP, "");

	/** Conventional Commits, sorted into the Keep a Changelog sections. **/
	public static final CONVENTIONAL:Array<Rule> = [
		rule("(?i)^\\w+" + SCOPE + "!: (.+)$", "Breaking changes"),
		typed("feat|feature", "Added"),
		typed("refactor|change|update|improve", "Changed"),
		typed("deprecate", "Deprecated"),
		typed("remove", "Removed"),
		typed("fix|bugfix|hotfix", "Fixed"),
		typed("perf", "Performance"),
		typed("security|sec", "Security"),
		typed("revert", "Reverted"),
		rule("^Revert \"(.+)\"$", "Reverted"),
		CHORES,
	];

	/** An emoji, also written without its variation selector or as a :shortcode:. **/
	static function emoji(emojis:Array<String>, codes:Array<String>, group:String):Rule {
		var options = [for (e in emojis) e + "(?:\u{FE0F})?"].concat([for (c in codes) ':$c:']);
		return rule("^(?:" + options.join("|") + ")\\s*(.+)$", group, group == DROP ? "" : "$1");
	}

	/** gitmoji.dev subjects such as "✨ Add x" or ":bug: Fix y". **/
	public static final GITMOJI:Array<Rule> = [
		emoji(["💥"], ["boom"], "Breaking changes"),
		emoji(["✨", "🎉"], ["sparkles", "tada"], "Added"),
		emoji(["♻", "🎨", "🚚", "⬆", "⬇", "💄", "🚸"], ["recycle", "art", "truck", "arrow_up", "arrow_down", "lipstick", "children_crossing"], "Changed"),
		emoji(["🗑"], ["wastebasket"], "Deprecated"),
		emoji(["🔥", "➖", "⚰"], ["fire", "heavy_minus_sign", "coffin"], "Removed"),
		emoji(["🐛", "🚑", "🩹", "✏"], ["bug", "ambulance", "adhesive_bandage", "pencil2"], "Fixed"),
		emoji(["⚡"], ["zap"], "Performance"),
		emoji(["🔒"], ["lock"], "Security"),
		emoji(["⏪"], ["rewind"], "Reverted"),
		emoji(["📝", "✅", "👷", "💚", "🔧", "🔖", "🚨", "🙈", "🚧", "🔨", "💡", "📄"],
			["memo", "white_check_mark", "construction_worker", "green_heart", "wrench", "bookmark", "rotating_light", "see_no_evil", "construction",
				"hammer", "bulb", "page_facing_up"], DROP),
	];

	/** A tag in brackets: "[Fix] x", "(added) y", "[NEW]: z". **/
	static function bracket(words:String, group:String):Rule
		return rule("(?i)^[\\[(](?:" + words + ")[\\])]:?\\s*(.+)$", group, group == DROP ? "" : "$1");

	public static final BRACKETS:Array<Rule> = [
		bracket("breaking|major", "Breaking changes"),
		bracket("add|added|new|feat|feature", "Added"),
		bracket("change|changed|update|updated|improve|improved|refactor", "Changed"),
		bracket("deprecate|deprecated", "Deprecated"),
		bracket("remove|removed|delete|deleted", "Removed"),
		bracket("fix|fixed|bug|bugfix|hotfix", "Fixed"),
		bracket("perf|performance", "Performance"),
		bracket("security|sec", "Security"),
		bracket("chore|docs|doc|ci|test|tests|build|wip", DROP),
	];

	/** The first word of a plain subject, as in "Fix crash on start" or "Added export". The whole subject is kept. **/
	static function verb(stems:String, group:String):Rule
		return rule("(?i)^((?:" + stems + ")(?:e|es|s|ed|d|ing)?\\b.+)$", group);

	public static final VERBS:Array<Rule> = [
		rule("(?i)^(?:wip\\b|bump(?:ed)? version|release v?\\d|merge (?:branch|pull request|remote-tracking)).*$", DROP, ""),
		verb("add|introduc|creat|implement|support|allow|enabl", "Added"),
		verb("chang|updat|improv|refactor|renam|mov|replac|rewrit|rewrote|rewritten|simplif(?:y|ie|ied|ying)|clean(?:s|ed|ing)? ?up|switch|upgrad", "Changed"),
		verb("deprecat", "Deprecated"),
		verb("remov|delet|drop(?:p(?:ed|ing))?", "Removed"),
		verb("fix|resolv|correct|repair|prevent", "Fixed"),
		verb("optimi[sz]|speed(?:s|ing)? up|sped up", "Performance"),
		verb("harden|sanitiz|secur", "Security"),
		verb("revert", "Reverted"),
	];

	public static inline final CUSTOM = "custom";

	public static final PRESETS:Array<{id:String, label:String, rules:Array<Rule>}> = [
		{id: "conventional", label: "Conventional commits", rules: CONVENTIONAL},
		{id: "gitmoji", label: "Gitmoji", rules: GITMOJI},
		{id: "brackets", label: "Tags in brackets", rules: BRACKETS},
		{id: "verbs", label: "Leading verb", rules: VERBS},
		{id: "all", label: "All of these", rules: CONVENTIONAL.concat(GITMOJI).concat(BRACKETS).concat(VERBS)},
		{id: "plain", label: "Plain list", rules: [CHORES, rule("^(.+)$", "Changes")]},
	];

	/**
		The rules a release uses: the library's own when it overrides them, otherwise the chosen template. Null when
		templates are off, which lists every commit subject as it is.
	**/
	public static function rulesFor(global:GlobalConfig, ?library:LibraryConfig):Null<Array<Rule>> {
		if (library != null && library.overrideRules)
			return library.rules;
		if (!global.useTemplates)
			return null;
		if (global.template != CUSTOM)
			for (preset in PRESETS)
				if (preset.id == global.template)
					return preset.rules;
		return global.rules;
	}

	public static function build(commits:Array<String>, rules:Null<Array<Rule>>, opts:NoteOptions, format:NoteFormat):String {
		if (rules == null)
			return [for (c in commits) '- ${clean(c, opts)}'].join("\n");
		var compiled = [for (r in rules) {rule: r, re: try new EReg(r.pattern, "") catch (e:Dynamic) null}];
		var groups = new Map<String, Array<String>>();

		for (c in commits) {
			var group = "Other";
			var text = c;
			for (cr in compiled) {
				if (cr.rule.active && cr.re != null && cr.re.match(c)) {
					group = cr.rule.group == "" ? "Other" : cr.rule.group;
					text = cr.re.replace(c, cr.rule.replace);
					break;
				}
			}
			if (group.toLowerCase() == DROP)
				continue;
			text = clean(text, opts);
			if (!groups.exists(group))
				groups.set(group, []);
			groups.get(group).push(text);
		}

		var order:Array<String> = [];
		for (r in rules)
			if (r.group != "Other" && groups.exists(r.group) && order.indexOf(r.group) < 0)
				order.push(r.group);
		if (groups.exists("Other"))
			order.push("Other");

		var blocks = [
			for (g in order)
				(format == Markdown ? '### $g' : '$g:') + "\n" + [for (t in groups.get(g)) '- $t'].join("\n")
		];
		return blocks.length == 0 ? "" : blocks.join("\n\n");
	}

	static function clean(text:String, opts:NoteOptions):String {
		if (opts.stripPrNumbers)
			text = ~/\s*\(#\d+\)\s*$/.replace(text, "");
		if (opts.capitalizeFirst && text.length > 0)
			text = text.charAt(0).toUpperCase() + text.substr(1);
		return text;
	}

	/** Returns an error message per rule with a pattern that does not compile (UI shows "Invalid regular expression"). **/
	public static function validate(rules:Null<Array<Rule>>):Array<Null<String>> {
		if (rules == null)
			return [];
		return [for (r in rules) try {
			new EReg(r.pattern, "");
			null;
		} catch (e:Dynamic) Std.string(e)];
	}
}
