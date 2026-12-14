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

	public static function preview():Void {
		var settings = Main.state.settings;
		Main.api("notes/preview", {
			commits: SAMPLES,
			rules: settings.rules,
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

	public static function view():Element {
		var settings:Dynamic = Main.state.settings;
		var rules:Array<Dynamic> = settings.rules;
		var presets:Array<Node> = [text("span", "lab", "Preset", "margin-right:4px")];
		var available:Array<Dynamic> = Main.state.presets;
		for (preset in available) {
			var source = haxe.Json.stringify(preset.rules);
			presets.push(button("btn " + (haxe.Json.stringify(rules) == source ? "sel" : ""), preset.label, () -> {
				settings.rules = haxe.Json.parse(source);
				save();
			}));
		}
		function toggle(field:String, label:String):Node {
			var on:Bool = Reflect.field(settings, field);
			return button("btn " + (on ? "on" : "off"), label, () -> {
				Reflect.setField(settings, field, !on);
				save();
			});
		}
		var formats:Array<Node> = [text("span", "lab", "Output", "margin-right:4px")];
		for (format in [false, true])
			formats.push(button("btn " + (markdown == format ? "sel" : ""), format ? "Markdown (GitHub)" : "Plain text (haxelib)", () -> {
				markdown = format;
				preview();
			}));

		return el("div", "cols", [
			el("div", "col", [
				text("h1", "", "Global release note rules"),
				text("div", "hint", "Applied to every library unless it overrides them in its Config tab."),
				el("div", "row", presets),
				Dom.rules(rules, errors, _ -> save()),
				button("btn sm", "Add rule", () -> {
					rules.push({pattern: "", replace: "$1", group: "Other", active: true});
					save();
				}, "align-self:flex-start"),
				text("div", "lab", "Clean-up tools"),
				el("div", "row", [toggle("stripPrNumbers", "Strip PR numbers"), toggle("capitalizeFirst", "Capitalize first letter")]),
				text("div", "hint",
					'First matching active rule wins. Group "drop" removes the commit. Unmatched commits go to Other. Replacements can use $$1, $$2.')
			], "flex:1.25 1 440px;gap:14px"),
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
