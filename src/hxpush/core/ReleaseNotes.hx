package hxpush.core;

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

	public static final CONVENTIONAL:Array<Rule> = [
		{pattern: "^feat(?:\\(.+?\\))?: (.+)$", replace: "$1", group: "Added", active: true},
		{pattern: "^fix(?:\\(.+?\\))?: (.+)$", replace: "$1", group: "Fixed", active: true},
		{pattern: "^(?:chore|docs|ci|test).*$", replace: "", group: DROP, active: true},
	];

	public static function build(commits:Array<String>, rules:Array<Rule>, opts:NoteOptions, format:NoteFormat):String {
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
			if (opts.stripPrNumbers)
				text = ~/\s*\(#\d+\)\s*$/.replace(text, "");
			if (opts.capitalizeFirst && text.length > 0)
				text = text.charAt(0).toUpperCase() + text.substr(1);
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

	/** Returns an error message per rule with a pattern that does not compile (UI shows "Invalid regular expression"). **/
	public static function validate(rules:Array<Rule>):Array<Null<String>> {
		return [for (r in rules) try {
			new EReg(r.pattern, "");
			null;
		} catch (e:Dynamic) Std.string(e)];
	}
}
