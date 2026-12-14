import Dom.*;
import js.html.Element;
import js.html.Node;

/** Global release note rules with a live preview, computed by the server. **/
class Templates {
	static var SAMPLES = [
		"feat(parser): add support for new target (#12)",
		"fix: null access when reading haxelib.json (#14)",
		"fix(cli): crash on empty input",
		"chore: bump dev dependencies",
		"docs: update readme",
		"perf!: new cache format",
		"✨ Add dark mode",
		":bug: Fix crash on resize",
		"[Removed] old --legacy flag",
		"Deprecate the v1 API"
	];

	static var markdown = false;
	static var output = "";
	static var errors:Array<String>;

	/** The rules the chosen template stands for, whether or not templates are on. **/
	public static function chosenRules():Array<Dynamic> {
		var settings:Dynamic = Main.state.settings;
		var available:Array<Dynamic> = Main.state.presets;
		for (preset in available)
			if (preset.id == settings.template)
				return preset.rules;
		return settings.rules;
	}

	public static function preview():Void {
		var settings = Main.state.settings;
		Main.api("notes/preview", {
			commits: SAMPLES,
			rules: settings.useTemplates == true ? chosenRules() : null,
			stripPrNumbers: settings.stripPrNumbers,
			capitalizeFirst: settings.capitalizeFirst,
			markdown: markdown
		}, result -> {
			output = result.text;
			errors = result.errors;
			Main.render();
		});
	}

	static function save():Void
		Main.api("settings/save", {settings: Main.state.settings}, _ -> preview());

	static function copyToCustom(rules:Array<Dynamic>):Void {
		var settings:Dynamic = Main.state.settings;
		settings.rules = haxe.Json.parse(haxe.Json.stringify(rules));
		settings.template = "custom";
		save();
	}

	public static function view():Element {
		var settings:Dynamic = Main.state.settings;
		var on = settings.useTemplates == true;
		var chosen:String = settings.template == null ? "conventional" : settings.template;
		var custom = chosen == "custom";
		var left:Array<Node> = [
			text("h1", "", "Release note templates"),
			text("div", "hint", "A template sorts commit subjects into sections such as Added and Fixed. A library can also use its own rules, set in its Config tab."),
			switcher("Use a template", on, v -> {
				settings.useTemplates = v;
				save();
			}, "", "align-self:flex-start")
		];
		if (!on)
			left.push(text("div", "hint", "Off: the release notes list the commit subjects since the last tag as written, newest first, one per line."));
		else {
			var available:Array<Dynamic> = Main.state.presets;
			var choices:Array<Node> = [text("span", "lab", "Template", "margin-right:4px")];
			for (preset in available)
				choices.push(button("btn " + (chosen == preset.id ? "sel" : ""), preset.label, () -> {
					settings.template = preset.id;
					save();
				}));
			choices.push(tip(button("btn " + (custom ? "sel" : ""), "Custom", () -> {
				settings.template = "custom";
				save();
			}), "Your own rules, kept in hxPush's settings"));
			left.push(el("div", "row", choices));
			var rules = chosenRules();
			if (custom) {
				left.push(Dom.rules(rules, errors, _ -> save()));
				left.push(button("btn", "Add rule", () -> {
					rules.push({pattern: "", replace: "$1", group: "Other", active: true});
					save();
				}, "align-self:flex-start"));
			} else {
				left.push(Dom.rules(rules, errors));
				left.push(el("div", "row", [
					button("btn", "Edit as custom template", () -> {
						if (haxe.Json.stringify(settings.rules) == haxe.Json.stringify(rules))
							copyToCustom(rules);
						else
							Dom.dialog("Replace your custom template?", "Your custom template is replaced by a copy of this one, which you can then edit.",
								"Replace", () -> copyToCustom(rules));
					}),
					text("span", "hint", "Built-in templates cannot be changed. Editing starts your custom template from a copy.")
				]));
			}
			left.push(text("div", "hint",
				'First matching active rule wins. Group "drop" leaves the commit out. Commits no rule matches go to Other. Replacements can use $$1, $$2.'));
		}
		if (on) {
			left.push(text("div", "lab", "Clean-up", "margin-top:8px"));
			left.push(el("div", "row", [
				switcher("Strip PR numbers", settings.stripPrNumbers == true, v -> {
					settings.stripPrNumbers = v;
					save();
				}),
				switcher("Capitalize first letter", settings.capitalizeFirst == true, v -> {
					settings.capitalizeFirst = v;
					save();
				})
			], "gap:24px"));
		}

		var formats:Array<Node> = [text("span", "lab", "Output", "margin-right:4px")];
		for (format in [false, true])
			formats.push(button("btn " + (markdown == format ? "sel" : ""), format ? "Markdown (GitHub)" : "Plain text (haxelib)", () -> {
				markdown = format;
				preview();
			}));

		return el("div", "cols", [
			el("div", "col", left, "flex:1.25 1 440px;gap:14px"),
			el("div", "col", [
				el("div", "row", formats),
				text("div", "lab", "Sample commits"),
				el("div", "panel mono", [for (c in SAMPLES) (text("div", "", c) : Node)], "padding:10px 12px;font-size:12px;line-height:1.7"),
				text("div", "lab", "Result"),
				text("pre", "code", output == "" ? "(nothing to show)" : output, "min-height:160px;font-size:13px")
			], "flex:1 1 320px;gap:12px")
		]);
	}
}
